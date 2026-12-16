import Carbon
import Foundation

enum Mode: String, CaseIterable {
    case monitor = "Monitor Only"
    case chord = "Direct ⌃⌥⌘M"
    case single = "Direct F13"
    case leftHand = "Direct ⌃⇧A"
    case custom = "Custom Shortcut"
    var hotKeyID: UInt32 {
        switch self {
        case .monitor: return 0
        case .chord: return 1
        case .single: return 2
        case .custom: return 3
        case .leftHand: return 4
        }
    }

    var code: UInt32 {
        switch self {
        case .chord: return UInt32(kVK_ANSI_M)
        case .single: return UInt32(kVK_F13)
        case .leftHand: return UInt32(kVK_ANSI_A)
        case .monitor, .custom: preconditionFailure("Expected a preset")
        }
    }

    var flags: UInt32 {
        switch self {
        case .chord: return UInt32(controlKey | optionKey | cmdKey)
        case .single: return 0
        case .leftHand: return UInt32(controlKey | shiftKey)
        case .monitor, .custom: preconditionFailure("Expected a preset")
        }
    }
}

final class Shortcut {
    private var release: (() -> Void)?
    private var down = false
    private(set) var mode = Mode.monitor
    private(set) var error: String?
    var recording = false
    var action: (() -> Void)?
    var keyUp: (() -> Void)?

    func select(_ next: Mode, register: (Mode) throws -> () -> Void) {
        if down { keyUp?() }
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
        if recording { return }
        if pressed { action?() } else { keyUp?() }
    }

    deinit { release?() }
}

final class Registrar {
    var custom = KeyBinding.load(.standard)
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
                guard key.id == registrar.shortcut.mode.hotKeyID else { return noErr }
                registrar.shortcut.event(registrar.shortcut.mode,
                                         pressed: GetEventKind(event) == kEventHotKeyPressed)
                return noErr
            }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        if mode == .custom && custom == nil {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(paramErr),
                          userInfo: [NSLocalizedDescriptionKey: "Choose a custom shortcut first"])
        }
        let binding = mode == .custom ? custom : nil
        var ref: EventHotKeyRef?
        let status = handler == nil ? OSStatus(eventNotHandledErr) :
            RegisterEventHotKey(binding?.code ?? mode.code, binding?.flags ?? mode.flags,
                EventHotKeyID(signature: Self.signature, id: mode.hotKeyID),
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
