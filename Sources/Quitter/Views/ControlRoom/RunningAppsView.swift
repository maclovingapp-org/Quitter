import SwiftUI
import QuitterCore

/// Running Apps: the expanded, multi-select version of the panel.
struct RunningAppsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion
    @State private var search = ""
    @State private var optionHeld = false

    private var settings: AppSettings { model.settings.settings }

    private var apps: [RunningApplication] {
        AppListQuery(searchText: search, filter: settings.runningFilter, sort: settings.runningSort)
            .apply(to: model.applications.apps, classifier: model.classifier, policies: model.policies.policies,
                   lastActivation: model.applications.lastActive, status: { model.status(for: $0) })
    }

    var body: some View {
        @Bindable var applications = model.applications
        let rows = apps
        let selected = model.applications.selectedApps

        Table(rows, selection: $applications.selection) {
            TableColumn("Application") { app in
                HStack(spacing: 7) {
                    AppIconView(image: model.icon(for: app), size: 18)
                    Text(app.displayName).lineLimit(1)
                }
                .help(app.bundleIdentifier ?? "No bundle identifier")
                .accessibilityElement(children: .combine)
            }
            .width(min: 170, ideal: 240)

            TableColumn("State") { app in
                if let status = model.status(for: app) {
                    StatusLabel(status: status)
                } else if app.activation == .accessory {
                    Text("Menu-bar app").foregroundStyle(.secondary)
                }
            }
            .width(min: 90, ideal: 120)

            TableColumn("Last Active") { app in
                Text(lastActiveText(app))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .width(min: 72, ideal: 96)
        }
        .tableStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: ApplicationIdentity.self) { ids in
            contextMenu(for: ids)
        } primaryAction: { ids in
            if let id = ids.first, let app = model.applications.app(for: id) { model.actions.activate(app) }
        }
        // ⌘⌫ / Delete in the table asks the selected apps to quit (Option: force quit).
        .onDeleteCommand {
            let force = NSEvent.modifierFlags.contains(.option)
            model.request(force ? .forceQuit : .quit, targets: selected, trigger: .controlRoom, host: .controlRoom)
        }
        .overlay {
            if rows.isEmpty { emptyState }
        }
        .animation(motion.standard, value: rows.map(\.id))
        .searchable(text: $search, placement: .toolbar, prompt: "Search apps")
        .navigationTitle("Running Apps")
        .navigationSubtitle(subtitle)
        .toolbar { toolbar(selected: selected) }
        .onModifierKeysChanged(mask: .option) { _, new in optionHeld = new.contains(.option) }
        // An overlay (not a safe-area bar) so the result never changes the split
        // view's minimum size while it is laying out.
        .safeAreaPadding(.bottom, model.actions.bulkRun == nil ? 0 : 58)
        .overlay(alignment: .bottom) {
            RunResultBar()
        }
        .inspector(isPresented: Binding(
            get: { settings.showInspector },
            set: { model.settings.settings.showInspector = $0 }
        )) {
            AppInspectorView()
                .inspectorColumnWidth(min: 230, ideal: 250, max: 340)
        }
    }

    private var subtitle: String {
        let n = model.applications.openCount
        let base = n == 1 ? "1 app open" : "\(n) apps open"
        let selected = model.applications.selection.count
        return selected > 0 ? "\(base) · \(selected) selected" : base
    }

    private func lastActiveText(_ app: RunningApplication) -> String {
        if app.isActive { return "Now" }
        guard let date = model.applications.lastActive[app.id] else { return "—" }
        if Date.now.timeIntervalSince(date) < 60 { return "Just now" }
        return date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
    }

    @ViewBuilder
    private var emptyState: some View {
        if !search.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            switch settings.runningFilter {
            case .all, .visible:
                ContentUnavailableView {
                    Label("Your desk is clear", systemImage: "checkmark.circle")
                } description: {
                    Text(settings.runningFilter == .all ? "No other apps are open." : "No visible apps.")
                }
            case .hidden:
                ContentUnavailableView("No hidden apps", systemImage: "eye.slash", description: Text("Apps you hide appear here."))
            case .keptOpen:
                ContentUnavailableView("No kept-open apps running", systemImage: "pin", description: Text("Apps with a Keep Open rule appear here while they run."))
            case .background:
                ContentUnavailableView("No menu-bar apps", systemImage: "menubar.rectangle", description: Text("Third-party menu-bar utilities appear here. System agents are never listed."))
            }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(selected: [RunningApplication]) -> some ToolbarContent {
        let busy = model.actions.isBulkBusy
        let descriptor = PrimaryActionDescriptor.resolve(optionHeld: optionHeld)

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.requestQuitAll(force: optionHeld, trigger: .controlRoom, host: .controlRoom)
            } label: {
                Label(optionHeld ? "Force Quit All" : "Quit All", systemImage: optionHeld ? "xmark.octagon.fill" : "rectangle.stack.badge.minus")
            }
            .help(optionHeld ? "Force quit every app except protected and kept-open ones" : "Ask every app to quit, except protected and kept-open ones")
            .disabled(busy || model.quitAllCount == 0)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.request(.hide, targets: selected, trigger: .controlRoom, host: .controlRoom)
            } label: {
                Label("Hide Selected", systemImage: "eye.slash")
            }
            .help("Hide the selected apps")
            .disabled(selected.isEmpty || busy)

            Button {
                model.request(descriptor.action, targets: selected, trigger: .controlRoom, host: .controlRoom)
            } label: {
                Label(descriptor.title, systemImage: descriptor.systemImage)
            }
            .tint(descriptor.isDestructive ? Theme.destructive : nil)
            .help(descriptor.help)
            .accessibilityValue(descriptor.accessibilityValue)
            .disabled(selected.isEmpty || busy)
        }

        ToolbarSpacer(.fixed)

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Picker("Show", selection: Binding(get: { settings.runningFilter }, set: { model.settings.settings.runningFilter = $0 })) {
                    ForEach(RunningAppFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Picker("Sort By", selection: Binding(get: { settings.runningSort }, set: { model.settings.settings.runningSort = $0 })) {
                    ForEach(RunningAppSort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Filter and Sort", systemImage: settings.runningFilter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
            }
            .help("Filter: \(settings.runningFilter.title). Sort: \(settings.runningSort.title).")

            Menu {
                Button("Select All") { model.applications.selectAll(in: apps) }
                Button("Clear Selection") { model.applications.clearSelection() }
                    .disabled(model.applications.selection.isEmpty)
                Divider()
                Button("Force Quit Selected…", role: .destructive) {
                    model.request(.forceQuit, targets: selected, trigger: .controlRoom, host: .controlRoom)
                }
                .disabled(selected.isEmpty || busy)
                Divider()
                Button("Refresh") { model.applications.refresh() }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
            .help("Selection and more actions")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                model.settings.settings.showInspector.toggle()
            } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help(settings.showInspector ? "Hide Inspector" : "Show Inspector")
        }
    }

    @ViewBuilder
    private func contextMenu(for ids: Set<ApplicationIdentity>) -> some View {
        let targets = model.applications.apps.filter { ids.contains($0.id) }
        if targets.count == 1, let app = targets.first {
            AppContextMenu(app: app, trigger: .controlRoom, host: .controlRoom)
        } else if !targets.isEmpty {
            Button("Quit \(targets.count) Apps") { model.request(.quit, targets: targets, trigger: .controlRoom, host: .controlRoom) }
            Button("Hide \(targets.count) Apps") { model.request(.hide, targets: targets, trigger: .controlRoom, host: .controlRoom) }
            Divider()
            Button("Force Quit \(targets.count) Apps…", role: .destructive) {
                model.request(.forceQuit, targets: targets, trigger: .controlRoom, host: .controlRoom)
            }
        }
    }
}

/// Progress and results of a bulk action, floating above the Control Room table.
struct RunResultBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion
    @Namespace private var glass

    var body: some View {
        if let run = model.actions.bulkRun {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        if run.isRunning {
                            ProgressView().controlSize(.small)
                            Text(run.progressTitle).monospacedDigit()
                        } else {
                            let summary = run.summary
                            Image(systemName: summary.isClean ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(summary.isClean ? Theme.accent : Theme.warning)
                            Text(summary.phrases.joined(separator: " · "))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(minWidth: 0)
                        }
                        Spacer(minLength: 12)
                        if run.phase == .submitting {
                            Button("Cancel") { model.actions.cancelBulk() }
                                .help("Stop sending quit requests that haven’t gone out yet")
                        } else if !run.isRunning, !run.attentionItems.isEmpty {
                            Button("Select Remaining") {
                                model.applications.selection = Set(run.attentionItems.map(\.id))
                                model.settings.settings.runningSort = .state
                            }
                            .help("Select the apps that didn’t quit so you can bring them forward, retry, or force quit")
                        }
                    }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .surfaceGlass(Capsule())
                    .glassEffectID("primary", in: glass)
                    .accessibilityElement(children: .contain)

                    if !run.isRunning {
                        Button {
                            model.actions.dismissResult()
                        } label: {
                            Image(systemName: "checkmark")
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .surfaceGlass(Circle(), interactive: true)
                        .glassEffectID("done", in: glass)
                        .help("Done")
                        .accessibilityLabel("Done")
                    }
                }
                .animation(motion.standard, value: run.isRunning)
            }
            .frame(minWidth: 0, maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }
}
