import SwiftUI
import QuitterCore

/// Per-app commands shared by the panel rows, the Control Room table, and the inspector.
/// Force Quit is last, separated, and marked destructive.
struct AppContextMenu: View {
    @Environment(AppModel.self) private var model
    let app: RunningApplication
    let trigger: ActionTrigger
    let host: PendingConfirmation.Host

    var body: some View {
        let classifier = model.classifier
        let protected = classifier.protection(of: app) != nil
        let keepRule = model.policies.keepOpenRule(for: app.bundleIdentifier)
        let autoRule = model.policies.autoQuitRule(for: app.bundleIdentifier)

        Button("Bring Forward", systemImage: "macwindow") { model.actions.activate(app) }

        if classifier.canHide(app) {
            if app.isHidden {
                Button("Unhide", systemImage: "eye") { model.actions.unhide(app) }
            } else {
                Button("Hide", systemImage: "eye.slash") { model.actions.hide(app, trigger: trigger) }
            }
        }

        Button("Quit", systemImage: "xmark.app") { model.actions.quit(app, trigger: trigger) }
            .disabled(protected || model.actions.pending.contains(app.id))

        if model.actions.attention[app.id] != nil {
            Button("Retry Quit", systemImage: "arrow.clockwise") { model.actions.quit(app, trigger: trigger) }
        }

        if let ref = AppReference(app), !protected {
            Divider()
            if let keepRule {
                Picker("Keep Open", selection: Binding(
                    get: { keepRule.behavior },
                    set: { model.policies.setKeepOpen(ref, behavior: $0) }
                )) {
                    ForEach(KeepOpenBehavior.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Button("Remove from Keep Open", systemImage: "pin.slash") { model.policies.removeKeepOpen(ref.bundleIdentifier) }
            } else {
                Menu("Keep Open", systemImage: "pin") {
                    Button("Keep Running") { model.policies.setKeepOpen(ref, behavior: .keepRunning) }
                    Button("Hide Instead of Quitting") { model.policies.setKeepOpen(ref, behavior: .hideInstead) }
                }
            }
            if autoRule != nil {
                Button("Remove from Auto Quit", systemImage: "timer") { model.policies.removeAutoQuit(ref.bundleIdentifier) }
            } else {
                Button("Add to Auto Quit…", systemImage: "timer") {
                    model.policies.addAutoQuit(ref)
                    model.destination = .autoQuit
                    model.windows.openControlRoom()
                }
            }
        }

        if app.bundleURL != nil {
            Divider()
            Button("Reveal in Finder", systemImage: "folder") { model.actions.revealInFinder(app) }
        }

        Divider()
        Button(model.settings.settings.confirmSingleForceQuit ? "Force Quit…" : "Force Quit", systemImage: "xmark.octagon.fill", role: .destructive) {
            model.requestForceQuit(app, trigger: trigger, host: host)
        }
        .disabled(protected)
    }
}
