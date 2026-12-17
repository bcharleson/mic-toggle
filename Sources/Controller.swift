import Foundation

enum Control { case mute, level }

enum State: Equatable {
    case unknown, unsupported, zeroUnverified, muted, unmuted
}

struct Device: Equatable {
    let id: UInt32
    let uid: String
    let name: String
}

protocol Hardware {
    func current() -> Device?
    func has(_ control: Control, on device: Device) -> Bool
    func read(_ control: Control, on device: Device) -> Float?
    func zeroIsSilent(on device: Device) -> Bool
    func currentDecibels(on device: Device) -> Float?
}

struct Snapshot: Equatable {
    let device: Device?
    let state: State
}

final class Controller {
    private let hardware: Hardware
    private var previous = Snapshot(device: nil, state: .unknown)

    init(_ hardware: Hardware) { self.hardware = hardware }

    // Every notification, timer tick and menu refresh uses this same baseline.
    func observe() -> (snapshot: Snapshot, cue: Cue?) {
        let next = snapshot()
        defer { previous = next }
        guard let device = next.device, device.uid == previous.device?.uid,
              device.id == previous.device?.id else { return (next, nil) }
        switch (previous.state, next.state) {
        case (.unmuted, .muted): return (next, .mute)
        case (.muted, .unmuted): return (next, .unmute)
        default: return (next, nil)
        }
    }

    private func snapshot() -> Snapshot {
        let unknown = Snapshot(device: nil, state: .unknown)
        guard let device = hardware.current() else { return unknown }
        let state = inspect(device)
        return hardware.current() == device ? Snapshot(device: device, state: state) : unknown
    }

    private func inspect(_ device: Device) -> State {
        let hasMute = hardware.has(.mute, on: device)
        if hasMute {
            guard let mute = hardware.read(.mute, on: device), mute == 0 || mute == 1 else {
                return .unknown
            }
            if mute == 1 { return .muted }
        }
        // A Quick Action can change gain without touching the mute bit.
        guard hardware.has(.level, on: device) else {
            return hasMute ? .unmuted : .unsupported
        }
        guard let level = hardware.read(.level, on: device), (0...1).contains(level) else {
            return .unknown
        }
        if level == 0 {
            // An external volume change may leave the mute bit clear. Some
            // drivers report the current dB value but lack scalar conversion.
            if let db = hardware.currentDecibels(on: device) {
                return db == -Float.infinity ? .muted : .zeroUnverified
            }
            return hardware.zeroIsSilent(on: device) ? .muted : .zeroUnverified
        }
        return hasMute || hardware.zeroIsSilent(on: device) ? .unmuted : .unsupported
    }
}

// A one-shot local observation. Only a confirmed mute is a successful mute check.
func statusReport(_ hardware: Hardware) -> (json: String, code: Int32) {
    let state = Controller(hardware).observe().snapshot.state
    let value: String
    let code: Int32
    switch state {
    case .muted: (value, code) = ("muted", 0)
    case .unmuted: (value, code) = ("unmuted", 1)
    case .unknown: (value, code) = ("unknown", 2)
    case .unsupported: (value, code) = ("unsupported", 2)
    case .zeroUnverified: (value, code) = ("zero_unverified", 2)
    }
    return (#"{"scope":"local_default_input","state":"\#(value)"}"#, code)
}

// Some drivers notify before the new value is readable. Refresh immediately
// and coalesce bursts into one follow-up. Both reads use the same observer.
final class InputRefresh {
    private var pending = false
    private let schedule: (@escaping () -> Void) -> Void
    private let refresh: () -> Void

    init(schedule: @escaping (@escaping () -> Void) -> Void, refresh: @escaping () -> Void) {
        self.schedule = schedule
        self.refresh = refresh
    }

    func notified() {
        refresh()
        guard !pending else { return }
        pending = true
        schedule { [weak self] in
            guard let self else { return }
            self.pending = false
            self.refresh()
        }
    }
}

// Sound cues confirm deliberate changes only. Outside services rewrite the
// mute bit on their own schedule. With Listen for Siri on, corespeechd opens
// and closes the built-in mic every few seconds. Those changes never cue.
struct CueGate {
    static let window: TimeInterval = 20
    static let limit = 4
    private var flips: [TimeInterval] = []
    var overridden: Bool { flips.count >= Self.limit }

    mutating func pass(_ snapshot: Snapshot, cue: Cue?, intentional: Bool, at now: TimeInterval) -> Cue? {
        flips.removeAll { now - $0 > Self.window }
        guard let cue else { return nil }
        if intentional { return cue }
        flips.append(now)
        return nil
    }
}

// Off stays off and on stays on. Remember the state the user last chose on
// each input (by UID) and quietly restore it when something else flips the
// mute bit. An input with no recorded choice is left alone. Restores are
// spaced out, and a sustained fight pauses the lock instead of spinning.
struct MuteLock {
    static let spacing: TimeInterval = 0.2
    static let burst = 15
    static let window: TimeInterval = 10
    static let pause: TimeInterval = 10
    private(set) var desired: [String: State]
    private var restores: [TimeInterval] = []
    private var pausedUntil: TimeInterval = -.infinity

    init(saved: [String: String] = [:]) {
        desired = saved.compactMapValues { $0 == "muted" ? .muted : ($0 == "unmuted" ? .unmuted : nil) }
    }

    var saved: [String: String] { desired.mapValues { $0 == .muted ? "muted" : "unmuted" } }

    func paused(at now: TimeInterval) -> Bool { now < pausedUntil }

    mutating func choose(_ state: State, for device: Device) {
        guard state == .muted || state == .unmuted else { return }
        desired[device.uid] = state
    }

    // The mute value to write now, or nil to leave the input alone.
    mutating func correction(for snapshot: Snapshot, at now: TimeInterval) -> Float? {
        guard let device = snapshot.device, let want = desired[device.uid],
              snapshot.state == .muted || snapshot.state == .unmuted, snapshot.state != want,
              !paused(at: now) else { return nil }
        restores.removeAll { now - $0 > Self.window }
        if let last = restores.last, now - last < Self.spacing { return nil }
        if restores.count >= Self.burst {
            pausedUntil = now + Self.pause
            restores.removeAll()
            return nil
        }
        restores.append(now)
        return want == .muted ? 1 : 0
    }
}
