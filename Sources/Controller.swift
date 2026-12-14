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
            return hardware.zeroIsSilent(on: device) ? .muted : .zeroUnverified
        }
        return hasMute || hardware.zeroIsSilent(on: device) ? .unmuted : .unsupported
    }
}
