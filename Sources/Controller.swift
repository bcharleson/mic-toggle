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

// Sound cues confirm deliberate changes. Some system services pulse the mute
// bit while restarting their own capture. With Listen for Siri on, corespeechd
// mutes and reopens the built-in mic every few seconds. Cue an outside change
// only after it holds, and stay silent while outside flips keep arriving.
struct CueGate {
    static let settle: TimeInterval = 0.75
    static let window: TimeInterval = 20
    static let limit = 4
    private var candidate: (cue: Cue, snapshot: Snapshot, since: TimeInterval)?
    private var flips: [TimeInterval] = []
    var waiting: Bool { candidate != nil }
    var overridden: Bool { flips.count >= Self.limit }

    mutating func pass(_ snapshot: Snapshot, cue: Cue?, intentional: Bool, at now: TimeInterval) -> Cue? {
        flips.removeAll { now - $0 > Self.window }
        if let cue {
            if intentional {
                candidate = nil
                return cue
            }
            flips.append(now)
            // A flip back before the first one settled was a pulse.
            if let pending = candidate, pending.cue != cue {
                candidate = nil
            } else {
                candidate = (cue, snapshot, now)
            }
            return nil
        }
        guard let pending = candidate else { return nil }
        guard snapshot == pending.snapshot else {
            candidate = nil
            return nil
        }
        guard now - pending.since >= Self.settle else { return nil }
        candidate = nil
        return overridden ? nil : pending.cue
    }
}
