import SwiftUI

enum SettingsPage: String, CaseIterable {
    case general = "General", updates = "Updates"
    var symbol: String { self == .general ? "gearshape" : "arrow.triangle.2.circlepath" }
}

struct GeneralSettings: Equatable {
    var shortcut = "Monitor Only"
    var hold = false
    var canChangeHold = false
    var canEdit = true
    var position = HUDPosition.off
    var hasPlacement = false
    var size = HUDSize(88)
    var warning: String?
}

enum SettingsAction {
    case shortcut, hold, position(HUDPosition), size(HUDSize)
}

@MainActor final class SettingsModel: ObservableObject {
    @Published var page = SettingsPage.general
    @Published var general = GeneralSettings()
    var perform: (SettingsAction) -> Void = { _ in }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var updates: Updates
    let version: String

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsPage.allCases, id: \.self, selection: $model.page) { page in
                Label(page.rawValue, systemImage: page.symbol).padding(.vertical, 3)
            }
            .listStyle(.sidebar)
            .frame(width: 162)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(model.page.rawValue).font(.title2.bold()).padding(.leading, 20).padding(.top, 20)
                Form {
                    if model.page == .general { generalRows } else { updateRows }
                }
                .formStyle(.grouped)
                .toggleStyle(.switch)
            }
        }
        .frame(width: 632, height: 412)
    }

    @ViewBuilder private var generalRows: some View {
        let current = model.general
        Section("Microphone") {
            LabeledContent("Keyboard shortcut") {
                Text(current.shortcut).foregroundStyle(.secondary)
                Button("Change…") { model.perform(.shortcut) }.disabled(!current.canEdit)
            }
            Toggle(isOn: Binding(get: { model.general.hold }, set: { _ in model.perform(.hold) })) {
                Text("Hold to Talk")
                Text(current.canChangeHold ? "Hold the shortcut to speak. Release to mute." :
                     "Choose a shortcut and mute the input first.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .disabled(!current.canChangeHold || !current.canEdit)
            if let warning = current.warning {
                Label(warning, systemImage: "exclamationmark.triangle").font(.caption)
            }
        }
        Section("Mic HUD") {
            Picker("Position", selection: Binding(get: { model.general.position },
                                                   set: { model.perform(.position($0)) })) {
                ForEach(HUDPosition.allCases.filter { $0 != .custom || current.hasPlacement || current.position == .custom },
                        id: \.self) { Text($0.rawValue).tag($0) }
            }
            HStack {
                Text("Size")
                Spacer()
                Slider(value: Binding(get: { Double(model.general.size.width) },
                                     set: { model.perform(.size(HUDSize($0))) }), in: 88...440)
                    .frame(width: 160).accessibilityLabel("HUD size")
                Text(String(format: "%.1f×", current.size.width / 88)).monospacedDigit()
                    .foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private var updateRows: some View {
        Section {
            LabeledContent("Mic Toggle version", value: version)
            LabeledContent("Last checked", value: updates.lastCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
            Toggle("Automatically check for updates",
                   isOn: Binding(get: { updates.automatic }, set: updates.setAutomatic))
                .disabled(!updates.enabled)
        }
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text(updates.message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(updates.available ? "View Update…" : "Check for Updates") { updates.check() }
                    .disabled(!updates.canCheck)
            }.padding(.vertical, 4)
        }
    }
}

@MainActor final class SettingsWindow {
    let model = SettingsModel()
    private let updates: Updates
    private var window: NSWindow?

    init(_ updates: Updates) { self.updates = updates }

    func show(_ page: SettingsPage) {
        model.page = page
        if window == nil {
            let info = Bundle.main.infoDictionary ?? [:]
            let version = info["CFBundleShortVersionString"] as? String ?? "—"
            let build = info["CFBundleVersion"] as? String ?? "—"
            let view = SettingsView(model: model, updates: updates, version: "\(version) (\(build))")
            let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.title = "Mic Toggle Settings"
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
