import Carbon
import Foundation

enum Mode: String, CaseIterable {
    case monitor = "Monitor Only"
    case chord = "Direct ⌃⌥⌘M"
    case single = "Direct F13"

    var code: UInt32 { UInt32(self == .chord ? kVK_ANSI_M : kVK_F13) }
    var flags: UInt32 { self == .chord ? UInt32(controlKey | optionKey | cmdKey) : 0 }
}

final class Shortcut {
    private var release: (() -> Void)?
    private var down = false
    private(set) var mode = Mode.monitor
    private(set) var error: String?
    var action: (() -> Void)?

    func select(_ next: Mode, register: (Mode) throws -> () -> Void) {
        release?()
        release = nil
        mode = .monitor
        down = false
        error = nil
        guard next != .monitor else { return }
        do {
            release = try register(next)
            mode = next
        } catch let failure {
            error = failure.localizedDescription
        }
    }

    func event(_ key: Mode, pressed: Bool) {
        guard mode != .monitor, mode == key, down != pressed else { return }
        down = pressed
        if pressed { action?() }
    }

    deinit { release?() }
}

final class Registrar {
    private var handler: EventHandlerRef?
    private let shortcut: Shortcut
    private static let signature: UInt32 = 0x4D696354

    init(_ shortcut: Shortcut) { self.shortcut = shortcut }

    func register(_ mode: Mode) throws -> () -> Void {
        if handler == nil {
            var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
                EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
            }
            InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
                guard status == noErr, key.signature == Registrar.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let registrar = Unmanaged<Registrar>.fromOpaque(context).takeUnretainedValue()
                registrar.shortcut.event(key.id == 1 ? .chord : .single,
                                         pressed: GetEventKind(event) == kEventHotKeyPressed)
                return noErr
            }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        var ref: EventHotKeyRef?
        let status = handler == nil ? OSStatus(eventNotHandledErr) :
            RegisterEventHotKey(mode.code, mode.flags,
                EventHotKeyID(signature: Self.signature, id: mode == .chord ? 1 : 2),
                GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else {
            let reason = status == eventHotKeyExistsErr ? "Shortcut already in use" : "Shortcut failed (\(status))"
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: reason])
        }
        return { UnregisterEventHotKey(ref) }
    }

    deinit { if let handler { RemoveEventHandler(handler) } }
}
