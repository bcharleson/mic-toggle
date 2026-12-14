import Foundation

protocol WritableHardware: Hardware {
    func writable(_ control: Control, on device: Device) -> Bool
    func write(_ value: Float, to control: Control, on device: Device) -> Bool
}

final class Direct {
    private let hardware: WritableHardware
    private let defaults: UserDefaults
    private var pending: (device: Device, control: Control, value: Float, state: State)?
    var busy: Bool { pending != nil }
    private(set) var message: String?

    init(_ hardware: WritableHardware, defaults: UserDefaults = .standard) {
        self.hardware = hardware
        self.defaults = defaults
    }

    // Only called for a registered shortcut, using a fresh observation.
    func toggle(_ snapshot: Snapshot) {
        guard !busy else { return }
        message = "Cannot verify this input"
        guard let device = snapshot.device,
              snapshot.state == .muted || snapshot.state == .unmuted else { return }
        let muting = snapshot.state == .unmuted
        let control: Control
        let target: Float
        var priorLevel: Float?
        let key = "savedInputLevel." + device.uid
        if hardware.has(.mute, on: device) {
            control = .mute
            guard hardware.read(.mute, on: device) == (muting ? 0 : 1) else {
                message = "Check the mute switch and input level"
                return
            }
            target = muting ? 1 : 0
        } else {
            control = .level
            guard hardware.has(.level, on: device), hardware.zeroIsSilent(on: device),
                  let level = hardware.read(.level, on: device),
                  (0...1).contains(level), (level > 0) == muting else { return }
            if muting {
                priorLevel = level
                target = 0
            } else {
                let saved = defaults.float(forKey: key)
                guard saved > 0, saved <= 1 else {
                    message = "Set an input level in Sound first"
                    return
                }
                target = saved
            }
        }
        guard hardware.writable(control, on: device) else {
            message = "Input control is read-only"
            return
        }
        guard hardware.current() == device else { message = "Default input changed"; return }
        pending = (device, control, target, muting ? .muted : .unmuted)
        message = nil
        if !hardware.write(target, to: control, on: device) {
            pending = nil
            message = "Input write failed"
        } else if let priorLevel {
            defaults.set(priorLevel, forKey: key)
        }
    }

    func verify(_ snapshot: Snapshot, timedOut: Bool = false) {
        guard let request = pending else { return }
        if snapshot.device != request.device {
            message = "Default input changed"
        } else if snapshot.state == request.state,
                  hardware.read(request.control, on: request.device) == request.value {
            message = nil
        } else if timedOut {
            message = "Couldn’t confirm the requested change"
        } else {
            return
        }
        pending = nil
    }
}
