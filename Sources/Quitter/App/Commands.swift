import SwiftUI
import QuitterCore

/// Standard menu-bar commands so every important action is reachable from
/// the keyboard and the menus, not only from buttons.
struct QuitterCommands: Commands {
    let model: AppModel

    private var selected: [RunningApplication] { model.applications.selectedApps }
    private var busy: Bool { model.actions.isBulkBusy }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandMenu("Apps") {
            Button("Quit Selected") {
                model.request(.quit, targets: selected, trigger: model.commandHost == .panel ? .popover : .controlRoom, host: model.commandHost)
            }
            .disabled(selected.isEmpty || busy)

            Button("Quit All Apps…") {
                model.requestQuitAll(trigger: model.commandHost == .panel ? .popover : .controlRoom, host: model.commandHost)
            }
            .disabled(busy || model.quitAllCount == 0)

            Button("Hide Selected") {
                model.request(.hide, targets: selected, trigger: model.commandHost == .panel ? .popover : .controlRoom, host: model.commandHost)
            }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(selected.isEmpty || busy)

            Button("Force Quit Selected…") {
                model.request(.forceQuit, targets: selected, trigger: model.commandHost == .panel ? .popover : .controlRoom, host: model.commandHost)
            }
            .disabled(selected.isEmpty || busy)

            Divider()

            Button("Bring Forward") {
                if let first = selected.first { model.actions.activate(first) }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(selected.count != 1)

            Divider()

            Button("Select All Apps") {
                model.applications.selectAll(in: model.applications.listedApps)
            }
            Button("Clear Selection") {
                model.applications.clearSelection()
            }
            .keyboardShortcut("a", modifiers: [.command, .option])
            .disabled(model.applications.selection.isEmpty)

            Divider()

            Button("Refresh") { model.applications.refresh() }
                .keyboardShortcut("r", modifiers: .command)
        }

        CommandGroup(before: .windowList) {
            Button("Control Room") { model.windows.openControlRoom() }
                .keyboardShortcut("0", modifiers: .command)
            Button("Show Quitter in Menu Bar") { model.statusItem?.showPanel(activating: true) }
                .disabled(!model.settings.settings.showMenuBarIcon)
            Divider()
        }

        CommandGroup(replacing: .help) {
            Button("Quitter Welcome Guide") { model.showOnboarding() }
            Button("Reveal Diagnostic Log in Finder") { model.revealLogs() }
        }
    }
}
