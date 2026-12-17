import AppKit

@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let updates = Updates()
    private lazy var settings = SettingsWindow(updates)
    private let updateItem = NSMenuItem()
    private let audio = Audio()
    private lazy var mic = Controller(audio)
    private lazy var direct = Direct(audio)
    private let shortcut = Shortcut()
    private lazy var registrar = Registrar(shortcut)
    private let modeItems = Mode.allCases.map { _ in NSMenuItem() }
    private let problem = NSMenuItem()
    private let holdItem = NSMenuItem(title: "Hold to Talk", action: #selector(changeHold), keyEquivalent: "")
    private var holdEnabled = UserDefaults.standard.bool(forKey: "holdToTalk")
    private var verification: Timer?
    private var cueGate = CueGate()
    private var muteLock = MuteLock(saved: UserDefaults.standard.dictionary(forKey: "muteLock") as? [String: String] ?? [:])
    private let menu = NSMenu()
    private let hudMenu = NSMenu()
    private let sizeMenu = NSMenu()
    private var hudSize = HUDSize.load(.standard)
    private var hud: MicHUD?
    private var hudPosition = HUDPosition(rawValue: UserDefaults.standard.string(forKey: "hudPosition") ?? "") ?? .off
    private let device = NSMenuItem()
    private let detail = NSMenuItem()
    private let inputHelp = NSMenuItem()
    private let warning = NSMenuItem()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private lazy var inputRefresh = InputRefresh(schedule: { action in
        let timer = Timer(timeInterval: 0.10, repeats: false) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
    }, refresh: { [weak self] in self?.refresh() })
    private var showingWarning = false
    private var displayed: Snapshot?
    private var stopListening: (() -> Void)?
    private let sounds: [Cue: NSSound?] = [
        .mute: NSSound(data: Cue.mute.wave),
        .unmute: NSSound(data: Cue.unmute.wave)
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.autoenablesItems = false
        menu.delegate = self
        for item in [device, detail, inputHelp, warning, problem] {
            item.isEnabled = false
            menu.addItem(item)
        }
        warning.title = "Sound cue unavailable"
        warning.isHidden = sounds.values.allSatisfy { $0 != nil }
        menu.addItem(.separator())
        shortcut.action = { [weak self] in self?.keyDown() }
        shortcut.keyUp = { [weak self] in self?.finishHold() }
        for (mode, item) in zip(Mode.allCases, modeItems) {
            item.title = mode.rawValue
            menu.addItem(item)
            let command: NSMenuItem
            if mode == .custom {
                item.target = self
                item.action = #selector(recordShortcut)
                continue
            }
            if mode == .monitor {
                command = item
            } else {
                let submenu = NSMenu()
                let notice: String
                switch mode {
                case .single: notice = "F13 will override its usual action"
                case .leftHand: notice = "Check other apps and terminal shortcuts first"
                default: notice = "Free this shortcut in other apps first"
                }
                submenu.addItem(withTitle: notice, action: nil, keyEquivalent: "")
                command = submenu.addItem(withTitle: "Enable " + mode.rawValue, action: nil, keyEquivalent: "")
                item.submenu = submenu
            }
            command.representedObject = mode.rawValue
            command.target = self
            command.action = #selector(selectMode(_:))
        }
        menu.addItem(.separator())
        holdItem.target = self
        menu.addItem(holdItem)
        let hudItem = menu.addItem(withTitle: "Mic HUD", action: nil, keyEquivalent: "")
        hudItem.submenu = hudMenu
        for position in HUDPosition.allCases {
            let item = hudMenu.addItem(withTitle: position.rawValue, action: #selector(selectHUD(_:)), keyEquivalent: "")
            item.target = self
            item.isHidden = position == .custom && HUDPlacement.load(from: .standard) == nil
            item.state = position == hudPosition ? .on : .off
        }
        hudMenu.addItem(.separator())
        hudMenu.addItem(withTitle: "Size", action: nil, keyEquivalent: "").submenu = sizeMenu
        for (index, title) in ["Compact", "Medium", "Large", "Extra Large", "Across the Room"].enumerated() {
            let item = sizeMenu.addItem(withTitle: title + " (\(index + 1)×)", action: #selector(selectSize(_:)), keyEquivalent: "")
            item.target = self
            item.tag = (index + 1) * 88
        }
        updateSizeMenu()
        menu.addItem(.separator())
        let preferences = menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        preferences.target = self
        settings.model.perform = { [weak self] action in self?.apply(action) }
        updateItem.target = self
        updateItem.action = #selector(checkUpdates)
        menu.addItem(updateItem)
        updates.menuChanged = { [weak self] in self?.updateMenu() }
        updates.start(UpdateConfiguration(info: Bundle.main.infoDictionary ?? [:])) { SparkleDriver(updates) }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mic Toggle", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        status.menu = menu
        let workspace = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                      NSWorkspace.screensDidSleepNotification] {
            workspace.addObserver(self, selector: #selector(interrupted(_:)), name: event, object: nil)
        }
        activate(Mode(rawValue: UserDefaults.standard.string(forKey: "directMode") ?? "") ?? .monitor)
        // Some devices don't reliably send property notifications.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { _ = self?.refresh() } }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func showSettings() { settings.show(.general) }

    private func updateMenu() {
        updateItem.title = updates.available ? "Update available…" :
            (updates.enabled ? "Check for Updates…" : "Updates Not Configured…")
        updateItem.isEnabled = !updates.enabled || updates.canCheck
        updateStatusTitle()
    }

    private func updateStatusTitle() {
        guard let button = status.button else { return }
        button.title = updates.available ? " Update available" : ""
        button.imagePosition = updates.available ? .imageLeading : .imageOnly
        button.setAccessibilityHelp(updates.available ? "Update available in the Mic Toggle menu" : nil)
    }

    @objc private func checkUpdates() {
        if updates.enabled { updates.check() } else { settings.show(.updates) }
    }

    private func apply(_ action: SettingsAction) {
        switch action {
        case .shortcut: recordShortcut()
        case .hold: if !direct.busy { changeHold() }
        case .position(let position): setHUDPosition(position); refresh()
        case .size(let size): saveSize(size); refresh()
        }
    }

    private func syncSettings() {
        let label = shortcut.mode == .custom ? registrar.custom?.label : shortcut.mode.rawValue
        let state = GeneralSettings(shortcut: label ?? "Monitor Only", hold: holdItem.state == .on,
            canChangeHold: holdItem.isEnabled, canEdit: !direct.busy, position: hudPosition,
            hasPlacement: HUDPlacement.load(from: .standard) != nil, size: hudSize, warning: shortcut.error)
        if settings.model.general != state { settings.model.general = state }
    }

    func applicationWillTerminate(_ notification: Notification) {
        direct.endHold()
        stopListening?()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func interrupted(_ notification: Notification) { finishHold() }

    @objc private func changeHold() {
        finishHold()
        guard shortcut.mode != .monitor, holdEnabled || refresh().state == .muted else { return }
        holdEnabled.toggle()
        UserDefaults.standard.set(holdEnabled, forKey: "holdToTalk")
        refresh()
    }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    private func updateSizeMenu() {
        for item in sizeMenu.items { item.state = CGFloat(item.tag) == hudSize.width ? .on : .off }
    }

    private func saveSize(_ size: HUDSize) {
        hudSize = size
        size.save(.standard)
        updateSizeMenu()
    }

    @objc private func selectSize(_ sender: NSMenuItem) {
        saveSize(HUDSize(CGFloat(sender.tag)))
        refresh()
    }

    @objc private func selectHUD(_ sender: NSMenuItem) {
        guard let position = HUDPosition(rawValue: sender.title) else { return }
        setHUDPosition(position)
        refresh()
    }

    private func setHUDPosition(_ position: HUDPosition) {
        hudPosition = position
        UserDefaults.standard.set(position.rawValue, forKey: "hudPosition")
        for item in hudMenu.items {
            if position == .custom { item.isHidden = false }
            item.state = item.title == position.rawValue ? .on : .off
        }
    }

    @objc private func recordShortcut() {
        guard !direct.busy else { return }
        shortcut.recording = true
        defer { shortcut.recording = false }
        guard let key = ShortcutRecorder.record() else { return }
        if key.mode == .custom { registrar.custom = key }
        activate(key.mode)
        if shortcut.mode == .custom { key.save(.standard) }
        if let error = shortcut.error {
            registrar.custom = KeyBinding.load(.standard)
            let alert = NSAlert()
            alert.messageText = error
            alert.informativeText = "Monitor Only is active. Choose another shortcut or free this one in the other app."
            alert.runModal()
        }
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = Mode(rawValue: raw) else { return }
        activate(mode)
    }

    private func activate(_ mode: Mode) {
        finishHold()
        shortcut.select(mode, register: registrar.register)
        UserDefaults.standard.set(shortcut.mode.rawValue, forKey: "directMode")
        for (option, item) in zip(Mode.allCases, modeItems) {
            if option == .custom {
                item.title = shortcut.mode == .custom ? "Change Shortcut (\(registrar.custom?.label ?? ""))…" : "Choose Shortcut…"
            }
            item.state = option == shortcut.mode ? .on : .off
        }
        refresh()
    }

    private func keyDown() {
        guard !direct.busy else { return }
        let snapshot = refresh()
        if holdEnabled { direct.beginHold(snapshot) } else { direct.toggle(snapshot) }
        refresh()
    }

    private func finishHold() {
        guard direct.holding else { return }
        direct.endHold()
        refresh()
    }

    private func updateVerificationTimer() {
        guard direct.checking else {
            verification?.invalidate()
            verification = nil
            return
        }
        guard verification == nil else { return }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.75
        let timer = Timer(timeInterval: 0.025, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { _ = self.refresh(timedOut: ProcessInfo.processInfo.systemUptime >= deadline) }
        }
        verification = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @discardableResult
    private func refresh(timedOut: Bool = false) -> Snapshot {
        // Only a pending shortcut, menu or HUD request counts as deliberate.
        let intentional = direct.busy
        let (current, observed) = mic.observe()
        let now = ProcessInfo.processInfo.systemUptime
        let cue = cueGate.pass(current, cue: observed, intentional: intentional, at: now)
        if intentional, observed != nil, let input = current.device {
            muteLock.choose(current.state, for: input)
            UserDefaults.standard.set(muteLock.saved, forKey: "muteLock")
        } else if !direct.busy {
            enforceLock(current, at: now)
        }
        direct.verify(current, timedOut: timedOut)
        updateVerificationTimer()
        let active = shortcut.mode != .monitor
        holdItem.isEnabled = active && (holdEnabled || current.state == .muted)
        holdItem.state = active && holdEnabled ? .on : .off
        holdItem.title = holdItem.isEnabled ? "Hold to Talk" :
            (active ? "Hold to Talk (mute first)" : "Hold to Talk (choose a shortcut)")
        let idleLive = holdItem.state == .on && !direct.busy && current.state == .unmuted
        let warnings = [direct.message, shortcut.error,
                        idleLive ? "Mic on · uncheck Hold to Talk to toggle" : nil,
                        muteLock.paused(at: now) ? "Mute keeps changing · lock paused" :
                            (cueGate.overridden ? "macOS keeps changing mute (Listen for Siri?) · restoring your choice" : nil)
                       ].compactMap { $0 }
        let issue = warnings.isEmpty ? nil : warnings.joined(separator: " · ")
        let note = issue ?? direct.holdDetail ?? ""
        let needsWarning = issue != nil
        // Recheck screen geometry even when the input has not changed.
        if hudPosition != .off && hud == nil {
            hud = MicHUD { [weak self] shown in
                guard let self, !self.direct.busy else { return }
                self.direct.toggleFromHUD(shown, current: self.refresh())
                self.refresh()
            }
            hud?.onResize = { [weak self] size in self?.saveSize(size) }
            hud?.onDrop = { [weak self] placement in
                placement.save(to: .standard)
                self?.setHUDPosition(.custom)
            }
        }
        hud?.hudSize = hudSize
        hud?.update(current, busy: direct.busy, at: hudPosition)
        syncSettings()
        play(cue)
        guard displayed != current || problem.title != note || showingWarning != needsWarning else { return current }
        showingWarning = needsWarning
        problem.title = note
        problem.isHidden = note.isEmpty
        if stopListening == nil || displayed?.device != current.device {
            stopListening?()
            stopListening = audio.listen(to: current.device) { [weak self] in self?.inputRefresh.notified() }
        }
        displayed = current
        detail.title = current.inputDetail
        inputHelp.title = current.inputHelp ?? ""
        inputHelp.isHidden = current.inputHelp == nil
        device.title = current.inputName ?? "Default input unidentified"
        if let button = status.button {
            updateStatusTitle()
            button.image = MicIcon(current.state).image(warning: issue != nil)
            button.needsDisplay = true
            let description = ["Default microphone", detail.title, device.title, current.inputHelp, issue ?? direct.holdDetail].compactMap { $0 }
            button.setAccessibilityLabel(description.joined(separator: ", "))
            button.toolTip = description.joined(separator: "\n")
        }
        return current
    }

    // A settled outside change can arrive after the display already matches.
    private func play(_ cue: Cue?) {
        guard let cue else { return }
        let sound = sounds[cue] ?? nil
        sound?.stop()
        warning.isHidden = sound?.play() == true
    }

    // Restore the user's last choice only through the mute bit, which every
    // locked input has. The write's own notification is outside, so silent.
    private func enforceLock(_ snapshot: Snapshot, at now: TimeInterval) {
        guard let input = snapshot.device, audio.has(.mute, on: input),
              let target = muteLock.desired[input.uid].map({ $0 == .muted ? Float(1) : 0 }),
              audio.read(.mute, on: input) != target, audio.matches(input),
              audio.writable(.mute, on: input),
              let value = muteLock.correction(for: snapshot, at: now) else { return }
        _ = audio.write(value, to: .mute, on: input)
    }
}

// Handle CLI requests before AppKit, preferences, sounds or key registration.
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--status"] {
    let result = statusReport(Audio())
    print(result.json)
    exit(result.code)
}
if arguments.contains(where: { $0.hasPrefix("--") }) {
    FileHandle.standardError.write(Data("Usage: MicToggle --status\n".utf8))
    exit(64)
}

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { App() }
application.delegate = delegate
application.run()
