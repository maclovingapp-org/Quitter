import SwiftUI
import QuitterCore

/// Auto Quit: per-app inactivity rules and the master switch.
struct AutoQuitView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rules = model.policies.autoQuitRules
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { model.settings.settings.autoQuitEnabled },
                    set: { model.settings.settings.autoQuitEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto Quit")
                        Text(masterStatus)
                            .font(.callout)
                            .foregroundStyle(model.autoQuit.statusLine == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.warning))
                    }
                }
                .toggleStyle(.switch)

                Picker("Pause after wake or login", selection: Binding(
                    get: { model.settings.settings.autoQuitGraceMinutes },
                    set: { model.settings.settings.autoQuitGraceMinutes = $0 }
                )) {
                    ForEach(AppSettings.graceOptions, id: \.self) { Text(AutoQuitDuration.label(minutes: $0)).tag($0) }
                }
            } footer: {
                Text("Quitter asks an app to quit after it hasn’t been in front for the time you choose. The app may still show its normal save dialog. The frontmost app is never quit, time while your Mac is asleep or locked doesn’t count, and Force Quit is never used.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                if rules.isEmpty {
                    InlineEmptyState(title: "No apps use Auto Quit", systemImage: "timer",
                                     message: "Add an app you often leave open, such as a chat or music app.")
                } else {
                    ForEach(rules) { rule in
                        AutoQuitRuleRow(rule: rule)
                    }
                }
            } header: {
                HStack {
                    Text("Apps")
                    Spacer()
                    AddAppMenu(excluded: Set(rules.map(\.bundleIdentifier))) { ref in
                        model.policies.addAutoQuit(ref)
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Auto Quit")
        .navigationSubtitle(model.settings.settings.autoQuitEnabled ? "On" : "Off")
    }

    private var masterStatus: String {
        if let line = model.autoQuit.statusLine { return line }
        if !model.settings.settings.autoQuitEnabled { return "Off. Nothing is quit automatically." }
        let active = model.policies.autoQuitRules.filter(\.isEnabled).count
        return active == 1 ? "On for 1 app" : "On for \(active) apps"
    }
}

private struct AutoQuitRuleRow: View {
    @Environment(AppModel.self) private var model
    let rule: AutoQuitRule
    @State private var showsCustom = false
    @State private var customMinutes = 45

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(image: model.icons.icon(bundlePath: rule.bundlePath, bundleIdentifier: rule.bundleIdentifier), size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.displayName)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Menu {
                ForEach(AutoQuitDuration.presets, id: \.self) { minutes in
                    Button {
                        model.policies.updateAutoQuit(rule.bundleIdentifier) { $0.idleMinutes = minutes }
                    } label: {
                        if rule.idleMinutes == minutes {
                            Label(AutoQuitDuration.label(minutes: minutes), systemImage: "checkmark")
                        } else {
                            Text(AutoQuitDuration.label(minutes: minutes))
                        }
                    }
                }
                Divider()
                Button("Custom…") {
                    customMinutes = rule.idleMinutes
                    showsCustom = true
                }
            } label: {
                Text("After \(AutoQuitDuration.label(minutes: rule.idleMinutes))")
            }
            .fixedSize()
            .accessibilityLabel("Quit \(rule.displayName) after")
            .accessibilityValue(AutoQuitDuration.label(minutes: rule.idleMinutes))
            .popover(isPresented: $showsCustom, arrowEdge: .bottom) {
                customEditor
            }

            Toggle("Enabled", isOn: Binding(
                get: { rule.isEnabled },
                set: { value in model.policies.updateAutoQuit(rule.bundleIdentifier) { $0.isEnabled = value } }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityLabel("Auto Quit \(rule.displayName)")

            Button {
                model.policies.removeAutoQuit(rule.bundleIdentifier)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove \(rule.displayName) from Auto Quit")
            .accessibilityLabel("Remove \(rule.displayName) from Auto Quit")
        }
        .padding(.vertical, 2)
    }

    private var customEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quit \(rule.displayName) after")
                .font(.headline)
            HStack {
                TextField("Minutes", value: $customMinutes, format: .number)
                    .frame(width: 70)
                    .multilineTextAlignment(.trailing)
                    .onSubmit(applyCustom)
                Stepper("Minutes", value: $customMinutes, in: AutoQuitDuration.minimumMinutes...AutoQuitDuration.maximumMinutes)
                    .labelsHidden()
                Text("minutes of inactivity")
                    .foregroundStyle(.secondary)
            }
            Text("Between 1 minute and 24 hours.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { showsCustom = false }
                    .keyboardShortcut(.cancelAction)
                Button("Set", action: applyCustom)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    private func applyCustom() {
        let minutes = AutoQuitDuration.clamp(customMinutes)
        model.policies.updateAutoQuit(rule.bundleIdentifier) { $0.idleMinutes = minutes }
        showsCustom = false
    }

    private var statusText: String {
        let instances = model.applications.apps.filter { $0.bundleIdentifier == rule.bundleIdentifier }
        guard !rule.isEnabled else {
            guard let app = instances.first else { return "Not running" }
            if app.isActive { return "In front now — the clock starts when you switch away" }
            if model.autoQuit.isDeclined(app.id) { return "Stayed open when asked. Waiting until you use it again." }
            if model.actions.pending.contains(app.id) { return "Asking to quit…" }
            if !model.settings.settings.autoQuitEnabled { return "Auto Quit is off" }
            if let deadline = model.autoQuit.deadline(for: app.id) {
                if deadline <= .now { return "Due now" }
                return "Will be asked to quit around \(deadline.formatted(date: .omitted, time: .shortened)) if unused"
            }
            return "Running"
        }
        return "Paused for this app"
    }
}
