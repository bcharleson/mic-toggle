import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let audio = Audio()
    private lazy var mic = Controller(audio)
    private lazy var direct = Direct(audio)
    private let shortcut = Shortcut()
    private lazy var registrar = Registrar(shortcut)
    private let modeItems = Mode.allCases.map { _ in NSMenuItem() }
    private let problem = NSMenuItem()
    private var verification: Timer?
    private let menu = NSMenu()
    private let device = NSMenuItem()
    private let detail = NSMenuItem()
    private let warning = NSMenuItem()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private lazy var inputRefresh = InputRefresh(schedule: { action in
        let timer = Timer(timeInterval: 0.10, repeats: false) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
    }, refresh: { [weak self] in self?.refresh() })
    private var displayed: Snapshot?
    private var stopListening: (() -> Void)?
    private let sounds: [Cue: NSSound?] = [
        .mute: NSSound(data: Cue.mute.wave),
        .unmute: NSSound(data: Cue.unmute.wave)
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.autoenablesItems = false
        menu.delegate = self
        for item in [device, detail, warning, problem] {
            item.isEnabled = false
            menu.addItem(item)
        }
        warning.title = "Sound cue unavailable"
        warning.isHidden = sounds.values.allSatisfy { $0 != nil }
        menu.addItem(.separator())
        shortcut.action = { [weak self] in self?.toggle() }
        for (mode, item) in zip(Mode.allCases, modeItems) {
            item.title = mode.rawValue
            menu.addItem(item)
            let command: NSMenuItem
            if mode == .monitor {
                command = item
            } else {
                let submenu = NSMenu()
                let notice = mode == .chord ? "Remove the Quick Action key first" : "F13 will override its usual action"
                submenu.addItem(withTitle: notice, action: nil, keyEquivalent: "")
                command = submenu.addItem(withTitle: "Enable " + mode.rawValue, action: nil, keyEquivalent: "")
                item.submenu = submenu
            }
            command.representedObject = mode.rawValue
            command.target = self
            command.action = #selector(selectMode(_:))
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mic Toggle", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        status.menu = menu
        activate(Mode(rawValue: UserDefaults.standard.string(forKey: "directMode") ?? "") ?? .monitor)
        // Some devices don't reliably send property notifications.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
    }

    func applicationWillTerminate(_ notification: Notification) { stopListening?() }

    func menuWillOpen(_ menu: NSMenu) { refresh() }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = Mode(rawValue: raw) else { return }
        activate(mode)
    }

    private func activate(_ mode: Mode) {
        shortcut.select(mode, register: registrar.register)
        UserDefaults.standard.set(shortcut.mode.rawValue, forKey: "directMode")
        for (option, item) in zip(Mode.allCases, modeItems) {
            item.state = option == shortcut.mode ? .on : .off
        }
        refresh()
    }

    private func toggle() {
        guard !direct.busy else { return }
        let snapshot = refresh()
        direct.toggle(snapshot)
        refresh()
        guard direct.busy else { return }
        // Only poll rapidly while a write is settling. Notifications can finish it sooner.
        let deadline = ProcessInfo.processInfo.systemUptime + 0.75
        let timer = Timer(timeInterval: 0.025, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.refresh(timedOut: ProcessInfo.processInfo.systemUptime >= deadline)
        }
        verification = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @discardableResult
    private func refresh(timedOut: Bool = false) -> Snapshot {
        let (current, cue) = mic.observe()
        direct.verify(current, timedOut: timedOut)
        if !direct.busy {
            verification?.invalidate()
            verification = nil
        }
        let issue = shortcut.error ?? (shortcut.mode == .monitor ? nil : direct.message)
        guard displayed != current || problem.title != (issue ?? "") else { return current }
        problem.title = issue ?? ""
        problem.isHidden = issue == nil
        if stopListening == nil || displayed?.device != current.device {
            stopListening?()
            stopListening = audio.listen(to: current.device) { [weak self] in self?.inputRefresh.notified() }
        }
        displayed = current
        detail.title = current.state.label
        device.title = current.device?.name ?? "Default input unavailable"
        if let button = status.button {
            button.title = ""
            button.imagePosition = .imageOnly
            button.image = MicIcon(current.state).image(warning: issue != nil)
            button.needsDisplay = true
            let description = ["Default microphone", detail.title, device.title, issue].compactMap { $0 }
            button.setAccessibilityLabel(description.joined(separator: ", "))
            button.toolTip = description.joined(separator: "\n")
        }
        if let cue {
            let sound = sounds[cue] ?? nil
            sound?.stop()
            warning.isHidden = sound?.play() == true
        }
        return current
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
let delegate = App()
application.delegate = delegate
application.run()
