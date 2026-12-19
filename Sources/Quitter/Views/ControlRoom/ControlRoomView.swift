import SwiftUI
import QuitterCore

/// The Control Room: Quitter's full management window.
struct ControlRoomView: View {
    @Environment(AppModel.self) private var model
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: Binding(
                get: { model.destination },
                set: { if let new = $0 { model.destination = new } }
            )) {
                ForEach(ControlRoomDestination.allCases) { destination in
                    Label(destination.title, systemImage: destination.systemImage)
                        .badge(badge(for: destination))
                        .tag(destination)
                }
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 240)
        } detail: {
            switch model.destination {
            case .runningApps: RunningAppsView()
            case .autoQuit: AutoQuitView()
            case .keepOpen: KeepOpenView()
            case .activity: ActivityView()
            }
        }
        .frame(minWidth: 740, minHeight: 440)
        .confirmationDialog(
            model.pendingConfirmation?.title ?? "",
            isPresented: Binding(
                get: { model.pendingConfirmation?.host == .controlRoom },
                set: { if !$0 { model.cancelPending() } }
            ),
            titleVisibility: .visible,
            presenting: model.pendingConfirmation
        ) { pending in
            Button(pending.confirmTitle, role: pending.action == .forceQuit ? .destructive : nil) {
                model.confirmPending()
            }
            Button("Cancel", role: .cancel) { model.cancelPending() }
        } message: { pending in
            Text(pending.message)
        }
    }

    private func badge(for destination: ControlRoomDestination) -> Int {
        switch destination {
        case .runningApps: model.actions.attention.count
        default: 0
        }
    }
}
