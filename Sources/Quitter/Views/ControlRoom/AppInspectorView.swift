import SwiftUI
import QuitterCore

/// Details and policies for the selected app. Shows only facts macOS
/// reports reliably — no guessed CPU, memory, or document state.
struct AppInspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let selected = model.applications.selectedApps
        Group {
            if selected.count == 1, let app = selected.first {
                SingleAppInspector(app: app)
            } else if selected.count > 1 {
                MultiAppInspector(apps: selected)
            } else {
                ContentUnavailableView("No Selection", systemImage: "macwindow", description: Text("Select an app to see its details and rules."))
            }
        }
    }
}

private struct SingleAppInspector: View {
    @Environment(AppModel.self) private var model
    let app: RunningApplication

    var body: some View {
        let protected = model.classifier.protection(of: app)
        let ref = AppReference(app)
        Form {
            Section {
                VStack(spacing: 8) {
                    AppIconView(image: model.icon(for: app), size: 64)
                    Text(app.displayName)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    if let status = model.status(for: app) {
                        StatusLabel(status: status)
                    }
                    if let attention = model.actions.attention[app.id] {
                        Text(attention)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }

            Section("Actions") {
                HStack {
                    Button("Bring Forward") { model.actions.activate(app) }
                    if model.classifier.canHide(app) {
                        Button(app.isHidden ? "Unhide" : "Hide") {
                            if app.isHidden { model.actions.unhide(app) } else { model.actions.hide(app, trigger: .controlRoom) }
                        }
                    }
                }
                HStack {
                    Button(model.actions.attention[app.id] != nil ? "Retry Quit" : "Quit") {
                        model.actions.quit(app, trigger: .controlRoom)
                    }
                    .disabled(protected != nil || model.actions.pending.contains(app.id))
                    Button("Force Quit…", role: .destructive) {
                        model.requestForceQuit(app, trigger: .controlRoom, host: .controlRoom)
                    }
                    .tint(Theme.destructive)
                    .disabled(protected != nil)
                }
                if protected != nil {
                    Text(protected == .system ? "macOS relies on this app, so Quitter won’t quit it." : "Quitter can’t quit itself.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Details") {
                LabeledContent("Bundle ID") {
                    Text(app.bundleIdentifier ?? "Not available").textSelection(.enabled)
                }
                LabeledContent("Location") {
                    if let url = app.bundleURL {
                        Button(url.deletingLastPathComponent().path) { model.actions.revealInFinder(app) }
                            .buttonStyle(.link)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .help("Reveal in Finder")
                    } else {
                        Text("Not available")
                    }
                }
                LabeledContent("State", value: stateText)
                LabeledContent("Process ID", value: String(app.pid))
                if let launch = app.launchDate {
                    LabeledContent("Launched", value: launch.formatted(date: .abbreviated, time: .shortened))
                }
                LabeledContent("Last Active", value: lastActive)
            }

            if let ref, protected == nil {
                Section {
                    Picker("Keep Open", selection: Binding<KeepOpenBehavior?>(
                        get: { model.policies.keepOpenRule(for: ref.bundleIdentifier)?.behavior },
                        set: { value in
                            if let value { model.policies.setKeepOpen(ref, behavior: value) } else { model.policies.removeKeepOpen(ref.bundleIdentifier) }
                        }
                    )) {
                        Text("Off").tag(KeepOpenBehavior?.none)
                        ForEach(KeepOpenBehavior.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }

                    Picker("Auto Quit", selection: Binding<Int?>(
                        get: { model.policies.autoQuitRule(for: ref.bundleIdentifier).flatMap { $0.isEnabled ? $0.idleMinutes : nil } },
                        set: { value in
                            if let value {
                                model.policies.addAutoQuit(ref, minutes: value)
                                model.policies.updateAutoQuit(ref.bundleIdentifier) { $0.idleMinutes = value; $0.isEnabled = true }
                            } else {
                                model.policies.removeAutoQuit(ref.bundleIdentifier)
                            }
                        }
                    )) {
                        Text("Off").tag(Int?.none)
                        ForEach(durationOptions(for: ref), id: \.self) { Text("After \(AutoQuitDuration.label(minutes: $0))").tag(Optional($0)) }
                    }
                } header: {
                    Text("Rules")
                } footer: {
                    if model.policies.autoQuitRule(for: ref.bundleIdentifier) != nil && !model.settings.settings.autoQuitEnabled {
                        Text("Auto Quit is turned off. Turn it on in the Auto Quit section.")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func durationOptions(for ref: AppReference) -> [Int] {
        var options = AutoQuitDuration.presets
        if let current = model.policies.autoQuitRule(for: ref.bundleIdentifier)?.idleMinutes, !options.contains(current) {
            options.append(current)
            options.sort()
        }
        return options
    }

    private var stateText: String {
        var parts: [String] = []
        if app.isActive { parts.append("Frontmost") }
        parts.append(app.isHidden ? "Hidden" : "Visible")
        if app.activation == .accessory { parts.append("Menu-bar app") }
        return parts.joined(separator: ", ")
    }

    private var lastActive: String {
        if app.isActive { return "Now" }
        guard let date = model.applications.lastActive[app.id] else { return "Not seen since Quitter started" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

private struct MultiAppInspector: View {
    @Environment(AppModel.self) private var model
    let apps: [RunningApplication]

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: -10) {
                ForEach(apps.prefix(5)) { app in
                    AppIconView(image: model.icon(for: app), size: 44)
                }
            }
            Text("\(apps.count) apps selected")
                .font(.title3.weight(.semibold))
            VStack(spacing: 8) {
                Button("Quit \(apps.count) Apps") { model.request(.quit, targets: apps, trigger: .controlRoom, host: .controlRoom) }
                Button("Hide \(apps.count) Apps") { model.request(.hide, targets: apps, trigger: .controlRoom, host: .controlRoom) }
                Button("Force Quit \(apps.count) Apps…", role: .destructive) {
                    model.request(.forceQuit, targets: apps, trigger: .controlRoom, host: .controlRoom)
                }
                .tint(Theme.destructive)
            }
            .controlSize(.large)
            .disabled(model.actions.isBulkBusy)
            Text("Keep Open rules apply. Each app can save your work before quitting.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
