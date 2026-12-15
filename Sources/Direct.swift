import Foundation

protocol WritableHardware: Hardware {
    func matches(_ device: Device) -> Bool
    func writable(_ control: Control, on device: Device) -> Bool
    func write(_ value: Float, to control: Control, on device: Device) -> Bool
}

final class Direct {
    private let hardware: WritableHardware
    private let defaults: UserDefaults
    private var pending: (device: Device, control: Control, value: Float, state: State)?
    private struct Hold {
        let device: Device
        let control: Control
        let started: TimeInterval
        var opened = false
        var closingSince: TimeInterval?
        var retried = false
        var muteValue: Float { control == .mute ? 1 : 0 }
    }
    private var hold: Hold?
    private let now: () -> TimeInterval
    static let holdLimit: TimeInterval = 30
    var busy: Bool { pending != nil || hold != nil }
    var checking: Bool { pending != nil || hold?.closingSince != nil }
    var holding: Bool { hold != nil && hold?.closingSince == nil }
    var holdDetail: String? {
        guard let hold else { return nil }
        if hold.closingSince != nil { return "Checking mute…" }
        return hold.opened ? "Hold to Talk · release to mute" : "Checking input…"
    }
    private(set) var message: String?

    init(_ hardware: WritableHardware, defaults: UserDefaults = .standard,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
        self.hardware = hardware
        self.defaults = defaults
    }

    // A click must never reverse a change that arrived after the badge was drawn.
    func toggleFromHUD(_ shown: Snapshot, current: Snapshot) {
        guard shown == current else { return }
        toggle(current)
    }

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

    func beginHold(_ snapshot: Snapshot) {
        guard !busy else { return }
        // The UI derives the idle warning directly from the current reading.
        guard snapshot.state == .muted else { return }
        // Reuse the regular verified write, including the saved gain, once.
        toggle(snapshot)
        if let request = pending {
            hold = Hold(device: request.device, control: request.control, started: now())
        }
    }

    // Always set an explicit mute, even if the open write has yet to settle.
    func endHold(reason: String? = nil) {
        guard var session = hold, session.closingSince == nil else { return }
        pending = nil
        session.closingSince = now()
        hold = session
        message = reason
        close(session)
    }

    private func close(_ session: Hold) {
        guard hardware.matches(session.device) else {
            hold = nil
            message = "Original mic unavailable · check mute"
            return
        }
        if !hardware.writable(session.control, on: session.device) ||
            !hardware.write(session.muteValue, to: session.control, on: session.device) {
            message = "Mute request failed · check the original mic"
        }
    }

    private func verifyHold(_ snapshot: Snapshot) {
        guard var session = hold else { return }
        if let since = session.closingSince {
            let elapsed = now() - since
            let muted = hardware.matches(session.device) &&
                hardware.read(session.control, on: session.device) == session.muteValue &&
                (snapshot.device != session.device || snapshot.state == .muted)
            // A short tap may read the old mute before a late open arrives.
            if muted && (session.opened || elapsed >= 0.75) {
                hold = nil
            } else if elapsed >= 0.75 {
                hold = nil
                message = "Mute unconfirmed · check the original mic"
            } else if !muted && !session.retried && elapsed >= 0.10 {
                session.retried = true
                hold = session
                close(session)
            }
            return
        }
        guard snapshot.device == session.device else {
            endHold(reason: "Input changed · check both microphones")
            return
        }
        if now() - session.started >= Self.holdLimit {
            endHold(reason: "Hold limit reached · release the key")
        } else if snapshot.state == .unmuted {
            if pending == nil {
                session.opened = true
                hold = session
            }
        } else if snapshot.state == .muted && session.opened {
            // Respect an external mute. Never reopen during this press.
            hold = nil
        } else if snapshot.state != .muted || pending == nil {
            endHold(reason: "Input uncertain · check microphone")
        }
    }

    func verify(_ snapshot: Snapshot, timedOut: Bool = false) {
        defer { verifyHold(snapshot) }
        guard let request = pending else { return }
        if snapshot.device != request.device {
            message = "Default input changed"
        } else if snapshot.state == request.state,
                  hardware.read(request.control, on: request.device) == request.value {
            message = nil
        } else if timedOut {
            message = "Couldn’t confirm the requested change"
            endHold(reason: message)
        } else {
            return
        }
        pending = nil
    }
}
