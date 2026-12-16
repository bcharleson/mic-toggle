import AppKit
import Carbon

struct KeyBinding: Codable, Equatable {
    let code: UInt32
    let flags: UInt32
    let name: String

    static let functions = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,
                            kVK_F10,kVK_F11,kVK_F12,kVK_F13,kVK_F14,kVK_F15,kVK_F16,kVK_F17,
                            kVK_F18,kVK_F19,kVK_F20]
    static let special = [kVK_Space: "Space", kVK_LeftArrow: "←", kVK_RightArrow: "→",
                          kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "Home", kVK_End: "End",
                          kVK_PageUp: "Page Up", kVK_PageDown: "Page Down"]

    init?(code: Int, modifiers: NSEvent.ModifierFlags, characters: String) {
        var bits = 0
        if modifiers.contains(.control) { bits |= controlKey }
        if modifiers.contains(.option) { bits |= optionKey }
        if modifiers.contains(.shift) { bits |= shiftKey }
        if modifiers.contains(.command) { bits |= cmdKey }
        if let index = Self.functions.firstIndex(of: code) {
            name = "F\(index + 1)"
        } else if let key = Self.special[code] {
            name = key
        } else {
            guard (0...127).contains(code), ![kVK_Escape, kVK_Return, kVK_Tab, kVK_Delete,
                kVK_ForwardDelete, kVK_ANSI_KeypadEnter].contains(code),
                !(kVK_Command...kVK_Function).contains(code),
                characters.count == 1, let scalar = characters.unicodeScalars.first,
                !CharacterSet.controlCharacters.contains(scalar), scalar.value < 0xF700 else { return nil }
            name = characters.uppercased()
        }
        self.code = UInt32(code)
        flags = UInt32(bits)
    }

    var label: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { flags & UInt32($0.0) != 0 }.map { $0.1 }.joined() + name
    }

    var mode: Mode {
        for mode in [Mode.chord, .single, .leftHand] where code == mode.code && flags == mode.flags { return mode }
        return .custom
    }

    func save(_ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: "customShortcut")
    }

    static func load(_ defaults: UserDefaults) -> Self? {
        guard let data = defaults.data(forKey: "customShortcut"),
              let key = try? JSONDecoder().decode(Self.self, from: data), key.code <= 127,
              key.flags & ~UInt32(cmdKey | shiftKey | optionKey | controlKey) == 0,
              !key.name.isEmpty else { return nil }
        return key
    }
}

enum ShortcutRecorder {
    static func record() -> KeyBinding? {
        let alert = NSAlert()
        alert.messageText = "Choose a microphone shortcut"
        alert.informativeText = "Press a single key or a combination, then click Enable. Avoid shortcuts used by macOS or other apps. Escape cancels."
        let enable = alert.addButton(withTitle: "Enable")
        enable.isEnabled = false
        enable.keyEquivalent = ""
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(wrappingLabelWithString: "Waiting for a key…")
        field.frame = NSRect(x: 0, y: 0, width: 340, height: 72)
        field.font = .systemFont(ofSize: 14, weight: .medium)
        alert.accessoryView = field
        var candidate: KeyBinding?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard alert.window.isKeyWindow else { return event }
            if event.keyCode == kVK_Escape { NSApp.abortModal(); return nil }
            guard !event.isARepeat else { return nil }
            candidate = KeyBinding(code: Int(event.keyCode), modifiers: event.modifierFlags,
                                   characters: event.characters(byApplyingModifiers: []) ?? "")
            enable.isEnabled = candidate != nil
            if let key = candidate {
                field.stringValue = key.label + "\nThis global shortcut overrides its normal action, including while typing."
            } else {
                field.stringValue = "Unsupported key. Try a letter, number, arrow or function key."
            }
            return nil
        }
        defer { if let monitor { NSEvent.removeMonitor(monitor) } }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn ? candidate : nil
    }
}
