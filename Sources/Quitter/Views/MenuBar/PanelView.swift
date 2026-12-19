import MaclovingKit
import AppKit
import SwiftUI
import QuitterCore

/// The menu-bar panel: a compact header, search, the running-app list, and the
/// floating action surface.
struct PanelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion

    @State private var optionHeld = false
    @State private var reviewingAttention = false
    @State private var searchFocusRequest = 0
    @FocusState private var focusedRow: ApplicationIdentity?

    private let rowHeight: CGFloat = 30
    private let surfaceReserve: CGFloat = 50

    private var visibleApps: [RunningApplication] {
        var apps = AppListQuery(searchText: model.panelSearch, filter: .all, sort: .name)
            .apply(to: model.applications.apps, classifier: model.classifier, policies: model.policies.policies)
        if model.panelShowsBackground {
            apps += AppListQuery(searchText: model.panelSearch, filter: .background, sort: .name)
                .apply(to: model.applications.apps, classifier: model.classifier, policies: model.policies.policies)
        }
        if reviewingAttention {
            apps = apps.filter { model.actions.attention[$0.id] != nil }
        }
        return apps
    }

    var body: some View {
        let apps = visibleApps
        VStack(spacing: 0) {
            header
            searchRow
            list(apps)
                .frame(height: listHeight(for: apps.count))
        }
        .frame(width: Theme.popoverWidth)
        .overlay(alignment: .bottom) {
            ActionSurface(optionHeld: optionHeld, visibleApps: apps, reviewingAttention: $reviewingAttention)
        }
        .onModifierKeysChanged(mask: .option) { _, new in
            optionHeld = new.contains(.option)
        }
        .onChange(of: model.panelPresentations) {
            reviewingAttention = false
            if model.actions.bulkRun?.isRunning == false, model.actions.bulkRun?.summary.isClean == true {
                model.actions.dismissResult()
            }
            // Keyboard focus starts in the list (NSPopover would otherwise pick the search field).
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(30))
                NSApp.keyWindow?.makeFirstResponder(nil)
                focusedRow = visibleApps.first?.id
            }
        }
        .onChange(of: model.actions.attention.isEmpty) { _, isEmpty in
            if isEmpty { reviewingAttention = false }
        }
        .resolvesMotion(appPreference: model.settings.settings.reduceMotion)
    }

    /// The panel shrinks for a few apps and never exceeds the visible screen.
    private func listHeight(for count: Int) -> CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 800
        let maxTotal = min(Theme.popoverMaxHeight, screen - 40)
        let chrome: CGFloat = 78
        let content = count == 0 ? 140 : CGFloat(count) * rowHeight + 8 + surfaceReserve
        return max(140, min(content, maxTotal - chrome))
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 7) {
                Image(nsImage: MenuBarSymbol.image(pointSize: 16))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("Quitter")
                    .font(.headline)
                Text(countText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                Spacer()
                Button {
                    model.statusItem?.closePanel()
                    model.windows.openControlRoom()
                } label: {
                    Image(systemName: "macwindow")
                }
                .help("Open Control Room")
                .accessibilityLabel("Open Control Room")

                Menu {
                    Toggle("Show Menu-Bar Apps", isOn: Bindable(model).panelShowsBackground)
                    Divider()
                    Button("Settings…") {
                        model.statusItem?.closePanel()
                        model.windows.openSettings()
                    }
                    .keyboardShortcut(",", modifiers: .command)
                    Button("Welcome Guide") {
                        model.statusItem?.closePanel()
                        model.showOnboarding()
                    }
                    Button("About Quitter") {
                        model.statusItem?.closePanel()
                        MaclovingAbout.show()
                    }
                    Button("Check for Updates…") {
                        model.statusItem?.closePanel()
                        model.macloving.updates.checkForUpdates()
                    }
                    Divider()
                    Button("Quit Quitter") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel("Quitter options")
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Quitter options")
            }
            .buttonStyle(.borderless)
            .accessibilityElement(children: .contain)

            if let status = statusText {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(statusIsWarning ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var countText: String {
        let n = model.applications.openCount
        return n == 1 ? "1 open" : "\(n) open"
    }

    private var statusText: String? {
        if let run = model.actions.bulkRun, run.isRunning { return run.statusLine }
        return model.autoQuit.statusLine
    }

    private var statusIsWarning: Bool {
        model.actions.bulkRun?.isRunning != true && model.autoQuit.statusLine != nil
    }

    // MARK: Search and selection

    private var searchRow: some View {
        HStack(spacing: 6) {
            NativeSearchField(
                text: Bindable(model).panelSearch,
                prompt: "Search apps",
                focusRequest: searchFocusRequest,
                onMoveToList: { focusedRow = visibleApps.first?.id },
                onEscapeWhenEmpty: { model.statusItem?.closePanel() }
            )
            .frame(height: 22)

            let count = model.applications.selection.count
            Button {
                model.applications.selectAll(in: visibleApps)
            } label: {
                Image(systemName: "checklist")
            }
            .disabled(visibleApps.isEmpty)
            .help("Select all listed apps that can be quit (⌘A)")
            .accessibilityLabel("Select All")

            Button {
                model.applications.clearSelection()
            } label: {
                Image(systemName: count == 0 ? "circle.dashed" : "xmark.circle.fill")
            }
            .disabled(count == 0)
            .help(count == 0 ? "Nothing selected" : "Clear the selection (\(count) selected)")
            .accessibilityLabel("Clear selection")
            .accessibilityValue(count == 1 ? "1 selected" : "\(count) selected")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    // MARK: List

    @ViewBuilder
    private func list(_ apps: [RunningApplication]) -> some View {
        if apps.isEmpty {
            emptyState
                .padding(.bottom, surfaceReserve)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(apps) { app in
                            PanelAppRow(
                                app: app,
                                isSelected: model.applications.selection.contains(app.id),
                                isFocused: focusedRow == app.id,
                                onToggle: { toggle(app) }
                            )
                            .focusable()
                            .focused($focusedRow, equals: app.id)
                            .id(app.id)
                            .transition(motion.rowTransition)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                    .animation(motion.standard, value: apps.map(\.id))
                }
                .contentMargins(.bottom, surfaceReserve, for: .scrollContent)
                .contentMargins(.bottom, surfaceReserve - 6, for: .scrollIndicators)
                .onChange(of: focusedRow) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
                .onKeyPress(keys: [.upArrow, .downArrow, .space, .return, .escape]) { press in
                    handleKey(press.key, apps: apps)
                }
                .onKeyPress(phases: .down) { press in
                    handleTyping(press, apps: apps)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if reviewingAttention {
            ContentUnavailableView("Nothing needs attention", systemImage: "checkmark.circle", description: Text("Every app you asked has quit."))
        } else if !model.panelSearch.isEmpty {
            ContentUnavailableView.search(text: model.panelSearch)
        } else {
            ContentUnavailableView {
                Label("Your desk is clear", systemImage: "checkmark.circle")
            } description: {
                Text("No other apps are open.")
            }
        }
    }

    private func toggle(_ app: RunningApplication) {
        withAnimation(motion.quick) { model.applications.toggleSelection(app.id) }
    }

    private func handleKey(_ key: KeyEquivalent, apps: [RunningApplication]) -> KeyPress.Result {
        let index = focusedRow.flatMap { id in apps.firstIndex { $0.id == id } }
        switch key {
        case .downArrow:
            focusedRow = apps[min((index ?? -1) + 1, apps.count - 1)].id
            return .handled
        case .upArrow:
            if let index, index == 0 {
                searchFocusRequest += 1
                focusedRow = nil
            } else {
                focusedRow = apps[max((index ?? 1) - 1, 0)].id
            }
            return .handled
        case .space:
            guard let index else { return .ignored }
            let app = apps[index]
            if SelectionReconciler.isSelectable(app, classifier: model.classifier), model.classifier.protection(of: app) == nil {
                toggle(app)
            }
            return .handled
        case .return:
            guard let index else { return .ignored }
            model.actions.activate(apps[index])
            model.statusItem?.closePanel()
            return .handled
        case .escape:
            if !model.panelSearch.isEmpty {
                model.panelSearch = ""
            } else {
                model.statusItem?.closePanel()
            }
            return .handled
        default:
            return .ignored
        }
    }

    /// ⌘A selects all; plain typing jumps to search.
    private func handleTyping(_ press: KeyPress, apps: [RunningApplication]) -> KeyPress.Result {
        if press.modifiers == .command, press.characters == "a" {
            model.applications.selectAll(in: apps)
            return .handled
        }
        // ⌘⌫ quits the selection; ⌥⌘⌫ force quits it (with confirmation for several apps).
        if press.key == .delete, press.modifiers.contains(.command) {
            let action: QuitAction = press.modifiers.contains(.option) ? .forceQuit : .quit
            model.request(action, targets: model.applications.selectedApps, trigger: .popover, host: .panel)
            return .handled
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
              let scalar = press.characters.unicodeScalars.first,
              CharacterSet.alphanumerics.contains(scalar) || press.characters == " " && false
        else { return .ignored }
        model.panelSearch += press.characters
        searchFocusRequest += 1
        return .handled
    }
}
