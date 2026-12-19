import MaclovingKit
import SwiftUI
import QuitterCore

/// The native Settings window.
enum SettingsTab: String, Hashable, CaseIterable {
    case general, shortcuts, automation, keepOpen, appearance, privacy, permissions, about
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView(selection: Bindable(model).settingsTab) {
            Tab("General", systemImage: "gearshape", value: SettingsTab.general) { GeneralSettingsView() }
            Tab("Shortcuts", systemImage: "command", value: SettingsTab.shortcuts) { ShortcutSettingsView() }
            Tab("Automation", systemImage: "timer", value: SettingsTab.automation) { AutomationSettingsView() }
            Tab("Keep Open", systemImage: "pin", value: SettingsTab.keepOpen) { KeepOpenSettingsView() }
            Tab("Appearance", systemImage: "circle.lefthalf.filled", value: SettingsTab.appearance) { AppearanceSettingsView() }
            Tab("Privacy", systemImage: "hand.raised", value: SettingsTab.privacy) { PrivacySettingsView() }
            Tab("Permissions", systemImage: "checkmark.shield", value: SettingsTab.permissions) {
                ScrollView { PermissionsOverview(compact: true).padding(20) }
            }
            Tab("About", systemImage: "info.circle", value: SettingsTab.about) { AboutSettingsView() }
        }
        .frame(width: 620)
        .frame(minHeight: 420)
    }
}

/// Binding helper for a single settings field.
extension AppModel {
    func setting<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings.settings[keyPath: keyPath] },
            set: { self.settings.settings[keyPath: keyPath] = $0 }
        )
    }
}

struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let launch = model.launchAtLogin
        Form {
            Section {
                Toggle("Launch at Login", isOn: Binding(
                    get: { launch.isOn },
                    set: { launch.setEnabled($0) }
                ))
                LabeledContent("Status", value: launch.state.title)
                    .foregroundStyle(.secondary)
                if launch.state == .requiresApproval {
                    Button("Open Login Items Settings…") { launch.openLoginItemsSettings() }
                }
                if let error = launch.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                        .font(.callout)
                }
            } footer: {
                Text("Uses the system Login Items service. Quitter only registers when you turn this on.")
            }

            Section("Menu Bar") {
                Toggle("Show menu-bar icon", isOn: Binding(
                    get: { model.settings.settings.showMenuBarIcon },
                    set: { value in
                        model.settings.settings.showMenuBarIcon = value
                        if !value { model.settings.settings.showDockIcon = true }
                    }
                ))
                Toggle("Show Dock icon", isOn: model.setting(\.showDockIcon))
                    .disabled(!model.settings.settings.showMenuBarIcon)
                if !model.settings.settings.showMenuBarIcon {
                    Text("The Dock icon stays on while the menu-bar icon is hidden, so Quitter is always reachable.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker("Clicking the menu-bar icon", selection: model.setting(\.menuBarClickBehavior)) {
                    Text("Opens the Quitter panel").tag(MenuBarClickBehavior.openPanel)
                    Text("Quits selected apps immediately").tag(MenuBarClickBehavior.quitImmediately)
                }
                if model.settings.settings.menuBarClickBehavior == .quitImmediately {
                    Label("One click asks your selected apps — or every app not kept open — to quit. Right-click or Option-click the icon to open the panel instead.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(Theme.warning)
                }
            }

            Section("Confirmations") {
                LabeledContent("Force quitting several apps") {
                    Text("Always asks").foregroundStyle(.secondary)
                }
                Toggle("Ask before Quit All", isOn: model.setting(\.confirmQuitAll))
                Toggle("Quit All leaves the app in front open", isOn: model.setting(\.quitAllSparesFrontmost))
                Toggle("Ask before force quitting a single app", isOn: model.setting(\.confirmSingleForceQuit))
                Toggle("Ask before quitting many apps at once", isOn: model.setting(\.confirmLargeQuit))
                if model.settings.settings.confirmLargeQuit {
                    Stepper("Ask at \(model.settings.settings.largeQuitThreshold) or more apps",
                            value: model.setting(\.largeQuitThreshold), in: 2...30)
                }
            }

            Section {
                Toggle("Restore last selection", isOn: model.setting(\.restoreLastSelection))
            } footer: {
                Text("Remembers which apps were selected, by app, and selects them again when they’re running.")
            }
        }
        .formStyle(.grouped)
        .onAppear { launch.refresh() }
    }
}

struct ShortcutSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                ForEach(ShortcutAction.allCases) { action in
                    LabeledContent {
                        ShortcutRecorder(action: action)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title)
                            Text(action.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } footer: {
                Text("Only Show Quitter has a shortcut to start with. Shortcuts that act on other apps stay off until you assign them, always use a normal quit, and respect Keep Open.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AutomationSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                Toggle("Auto Quit", isOn: model.setting(\.autoQuitEnabled))
                    .toggleStyle(.switch)
                if let line = model.autoQuit.statusLine {
                    Label(line, systemImage: "pause.circle")
                        .foregroundStyle(.secondary)
                }
                Picker("Pause after wake or login", selection: model.setting(\.autoQuitGraceMinutes)) {
                    ForEach(AppSettings.graceOptions, id: \.self) { Text(AutoQuitDuration.label(minutes: $0)).tag($0) }
                }
            } footer: {
                Text("Off by default. Only apps you add are ever quit automatically, with a normal quit — never Force Quit.")
            }

            Section {
                Toggle("Notify me when an app stays open", isOn: Binding(
                    get: { model.settings.settings.notifyAutomationFailures },
                    set: { value in
                        model.settings.settings.notifyAutomationFailures = value
                        if value {
                            Task {
                                await model.notifier.refreshStatus()
                                if model.notifier.status == .notDetermined {
                                    _ = await model.notifier.requestPermission()
                                }
                            }
                        }
                    }
                ))
                if model.settings.settings.notifyAutomationFailures && model.notifier.status == .denied {
                    Label("Notifications are turned off for Quitter in System Settings.", systemImage: "bell.slash")
                        .foregroundStyle(Theme.warning)
                        .font(.callout)
                    Button("Open Notification Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            } footer: {
                Text("Only for Auto Quit requests an app declines. Turning this on asks macOS for permission to show notifications.")
            }

            Section {
                LabeledContent("Apps using Auto Quit", value: "\(model.policies.autoQuitRules.filter(\.isEnabled).count)")
                Button("Manage Auto Quit Apps…") {
                    model.destination = .autoQuit
                    model.windows.openControlRoom()
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct KeepOpenSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rules = model.policies.keepOpenRules
        Form {
            Section {
                if rules.isEmpty {
                    Text("No apps are kept open.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rules) { KeepOpenRuleRow(rule: $0) }
                }
            } header: {
                HStack {
                    Text("Keep Open")
                    Spacer()
                    AddAppMenu(excluded: Set(rules.map(\.bundleIdentifier))) { ref in
                        model.policies.setKeepOpen(ref, behavior: .keepRunning)
                    }
                    .controlSize(.small)
                }
            } footer: {
                Text("Rules are kept even when the app isn’t running. Finder, the Dock, and other core parts of macOS are always protected.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AppearanceSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: model.setting(\.appearance)) {
                    ForEach(AppearancePreference.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Reduce animation in Quitter", isOn: model.setting(\.reduceMotion))
                Toggle("Show app count in the menu bar", isOn: model.setting(\.showMenuBarCount))
                    .disabled(!model.settings.settings.showMenuBarIcon)
            } footer: {
                Text("Quitter also follows Reduce Motion, Reduce Transparency, and Increase Contrast from Accessibility settings.")
            }
        }
        .formStyle(.grouped)
    }
}

struct PrivacySettingsView: View {
    var body: some View {
        Form {
            Section {
                Label("No analytics or tracking", systemImage: "chart.bar.xaxis")
                Label("Only goes online to check macloving.app for updates", systemImage: "network")
                Label("No accounts", systemImage: "person.crop.circle.badge.xmark")
                Label("Never looks inside your apps or documents", systemImage: "doc.text.magnifyingglass")
                Label("Settings and activity stay on this Mac", systemImage: "internaldrive")
            } footer: {
                Text("Quitter sees the list of running apps that macOS provides to every app, and asks them to quit, hide, or come forward using standard system requests. It needs no special permissions.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AboutSettingsView: View {
    @Environment(AppModel.self) private var model

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "Version \(short)"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quitter").font(.title2.weight(.semibold))
                        Text("A clear desk for your Mac.").foregroundStyle(.secondary)
                        Text(version).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .padding(.vertical, 4)
                LabeledContent("Requires", value: "macOS 26 or later")
            }
            Section {
                Button("About Quitter") { MaclovingAbout.show() }
                Button("Check for Updates…") { model.macloving.updates.checkForUpdates() }
                Button("Show Welcome Guide") { model.showOnboarding() }
                Button("Reveal Diagnostic Log in Finder") { model.revealLogs() }
                Button("Quit Quitter") { NSApp.terminate(nil) }
            } footer: {
                Text("The diagnostic log lists Quitter’s own actions and errors — app names and results only.")
            }
        }
        .formStyle(.grouped)
    }
}
