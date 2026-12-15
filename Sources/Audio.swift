import CoreAudio
import Foundation

struct Audio: Hardware {
    private typealias Address = AudioObjectPropertyAddress
    private func address(_ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Address {
        Address(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func property(_ control: Control) -> Address {
        address(control == .mute ? kAudioDevicePropertyMute : kAudioDevicePropertyVolumeScalar,
                kAudioDevicePropertyScopeInput)
    }

    private func get<T>(_ id: AudioObjectID, _ property: Address, _ initial: T) -> T? {
        var address = property
        var value = initial
        let expected = UInt32(MemoryLayout<T>.size)
        var size = expected
        let status = withUnsafeMutableBytes(of: &value) {
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr && size == expected ? value : nil
    }

    private func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        let result = get(id, address(selector), Optional<Unmanaged<CFString>>.none)
        return result.flatMap { $0?.takeRetainedValue() as String? }
    }

    func current() -> Device? {
        guard let id = get(AudioObjectID(kAudioObjectSystemObject),
                           address(kAudioHardwarePropertyDefaultInputDevice), UInt32(0)),
              id != kAudioObjectUnknown,
              get(id, address(kAudioDevicePropertyDeviceIsAlive), UInt32(0)) == 1,
              let uid = string(id, kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
        return Device(id: id, uid: uid, name: string(id, kAudioObjectPropertyName) ?? "Default input")
    }

    func has(_ control: Control, on device: Device) -> Bool {
        var address = property(control)
        return AudioObjectHasProperty(device.id, &address)
    }

    func read(_ control: Control, on device: Device) -> Float? {
        switch control {
        case .mute: return get(device.id, property(control), UInt32(0)).map { Float($0) }
        case .level: return get(device.id, property(control), Float(0))
        }
    }

    private var decibels: Address {
        address(kAudioDevicePropertyVolumeDecibels, kAudioDevicePropertyScopeInput)
    }

    func currentDecibels(on device: Device) -> Float? {
        var property = decibels
        guard AudioObjectHasProperty(device.id, &property) else { return nil }
        // Invalid or temporarily unreadable current gain cannot prove silence.
        return get(device.id, property, Float.nan) ?? .nan
    }

    func zeroIsSilent(on device: Device) -> Bool {
        let conversion = address(kAudioDevicePropertyVolumeScalarToDecibels, kAudioDevicePropertyScopeInput)
        return get(device.id, conversion, Float(0)) == -Float.infinity
    }

    // Return a cancellation closure holding the exact block used to subscribe.
    func listen(to device: Device?, changed: @escaping () -> Void) -> () -> Void {
        var registrations: [(AudioObjectID, Address)] = []
        let listener: AudioObjectPropertyListenerBlock = { _, _ in changed() }
        func add(_ id: AudioObjectID, _ property: Address) {
            var address = property
            if AudioObjectAddPropertyListenerBlock(id, &address, .main, listener) == noErr {
                registrations.append((id, address))
            }
        }
        add(AudioObjectID(kAudioObjectSystemObject), address(kAudioHardwarePropertyDefaultInputDevice))
        if let device {
            add(device.id, address(kAudioDevicePropertyDeviceIsAlive))
            var db = decibels
            if AudioObjectHasProperty(device.id, &db) { add(device.id, db) }
            for control in [Control.mute, .level] where has(control, on: device) {
                add(device.id, property(control))
            }
        }
        return {
            for (id, property) in registrations {
                var address = property
                AudioObjectRemovePropertyListenerBlock(id, &address, .main, listener)
            }
        }
    }
}

extension Audio: WritableHardware {
    // A key-up can arrive after a default-device switch. Never close a
    // replacement device that happens to reuse the original audio object ID.
    func matches(_ device: Device) -> Bool {
        get(device.id, address(kAudioDevicePropertyDeviceIsAlive), UInt32(0)) == 1 &&
            string(device.id, kAudioDevicePropertyDeviceUID) == device.uid
    }

    func writable(_ control: Control, on device: Device) -> Bool {
        var address = property(control)
        var flag = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(device.id, &address, &flag) == noErr && flag.boolValue
    }

    func write(_ value: Float, to control: Control, on device: Device) -> Bool {
        var address = property(control)
        var bits = control == .mute ? UInt32(value) : value.bitPattern
        return AudioObjectSetPropertyData(device.id, &address, 0, nil, 4, &bits) == noErr
    }
}
