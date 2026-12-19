import SwiftUI
import QuitterCore

/// Keep Open: apps that bulk and automated quits leave alone (or hide instead).
struct KeepOpenView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rules = model.policies.keepOpenRules
        Form {
            Section {
                if rules.isEmpty {
                    InlineEmptyState(title: "No apps are kept open", systemImage: "pin",
                                     message: "Add apps you always want running, like a password manager or music player. You can still quit them one at a time.")
                } else {
                    ForEach(rules) { rule in
                        KeepOpenRuleRow(rule: rule)
                    }
                }
            } header: {
                HStack {
                    Text("Apps")
                    Spacer()
                    AddAppMenu(excluded: Set(rules.map(\.bundleIdentifier))) { ref in
                        model.policies.setKeepOpen(ref, behavior: .keepRunning)
                    }
                    .controlSize(.small)
                }
            } footer: {
                Text("Keep Open rules apply to Quit Selected, shortcuts, one-click quitting, and Auto Quit. Choosing Quit on a single app still quits it.")
            }

            Section {
                ForEach(protectedNames, id: \.self) { name in
                    Label(name, systemImage: "lock.fill")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Always Protected")
            } footer: {
                Text("macOS relies on these, so Quitter never quits or force quits them. Quitter also never quits itself.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Keep Open")
    }

    private var protectedNames: [String] {
        ["Finder", "Dock", "SystemUIServer", "Control Center", "Notification Center", "Spotlight", "Window Server", "Login Window"]
    }
}

struct KeepOpenRuleRow: View {
    @Environment(AppModel.self) private var model
    let rule: KeepOpenRule

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(image: model.icons.icon(bundlePath: rule.bundlePath, bundleIdentifier: rule.bundleIdentifier), size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.displayName)
                Text(isRunning ? "Running" : "Not running")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Behavior", selection: Binding(
                get: { rule.behavior },
                set: { model.policies.setKeepOpen(AppReference(bundleIdentifier: rule.bundleIdentifier, name: rule.displayName, bundlePath: rule.bundlePath), behavior: $0) }
            )) {
                ForEach(KeepOpenBehavior.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("\(rule.displayName) behavior")

            Button {
                model.policies.removeKeepOpen(rule.bundleIdentifier)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove \(rule.displayName) from Keep Open")
            .accessibilityLabel("Remove \(rule.displayName) from Keep Open")
        }
        .padding(.vertical, 2)
    }

    private var isRunning: Bool {
        model.applications.apps.contains { $0.bundleIdentifier == rule.bundleIdentifier }
    }
}
