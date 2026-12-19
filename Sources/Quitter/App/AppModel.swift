import AppKit
import MaclovingKit
import Observation
import SwiftUI
import QuitterCore

/// A request waiting for the person to confirm, shown inline on the action
/// surface (menu-bar panel) or as a dialog (Control Room).
struct PendingConfirmation: Identifiable, Equatable {
    enum Host: Equatable { case panel, controlRoom }

    let id = UUID()
    var action: QuitAction
    var targets: [RunningApplication]
    var trigger: ActionTrigger
    var scope: RequestScope
    var host: Host
    /// Quit All rather than a hand-picked selection.
    var isQuitAll = false
    /// Apps in `targets` that Keep Open rules will leave running.
    var keptOpenCount = 0

    var title: String {
        let n = targets.count - keptOpenCount
        if isQuitAll {
            let noun = n == 1 ? "1 app" : "all \(n) apps"
            return action == .forceQuit ? "Force quit \(noun)?" : "Quit \(noun)?"
        }
        switch action {
        case .forceQuit:
            return n == 1 ? "Force quit \(targets[0].displayName)?" : "Force quit \(n) apps?"
        case .quit:
            return "Quit \(n) apps?"
        case .hide:
            return "Hide \(n) apps?"
        }
    }

    var message: String {
        var text = switch action {
        case .forceQuit: "Unsaved changes in \(targets.count == 1 ? "it" : "these apps") will be lost."
        case .quit: "Each app is asked to quit and can save your work first."
        case .hide: "Their windows will be hidden."
        }
        if keptOpenCount > 0 {
            text += keptOpenCount == 1 ? " 1 kept-open app stays running." : " \(keptOpenCount) kept-open apps stay running."
        }
        return text
    }

    var confirmTitle: String {
        if isQuitAll { return action == .forceQuit ? "Force Quit All" : "Quit All" }
        return action == .forceQuit ? "Force Quit" : action.title
    }
}

/// The app's composition root: owns every store and service and exposes the
/// high-level intents used by views, menus, and shortcuts.
@Observable
final class AppModel {
    /// Update checks, the About window and Report a Problem. Free app: no sign-in.
    let macloving = Macloving(appSlug: "quitter")
    let settings: SettingsStore
    let policies: PolicyStore
    let activity: ActivityStore
    let onboarding = OnboardingStore()
    let applications: ApplicationStore
    let session = SessionStateService()
    let actions: ApplicationActionService
    let autoQuit: AutoQuitService
    let shortcuts = GlobalShortcutService()
    let launchAtLogin = LaunchAtLoginService()
    let icons = IconService()
    let notifier = NotificationService()
    @ObservationIgnored let windows = WindowRouter()
    @ObservationIgnored private var observer: WorkspaceObserver?
    @ObservationIgnored var statusItem: StatusItemController?

    /// Waiting for the person to confirm a destructive or large action.
    var pendingConfirmation: PendingConfirmation?
    /// Search text in the menu-bar panel.
    var panelSearch = ""
    /// Shows background (menu-bar) apps in the panel list.
    var panelShowsBackground = false
    /// Incremented each time the panel opens, so it can reset focus.
    var panelPresentations = 0
    /// The selected Settings tab.
    var settingsTab: SettingsTab = .general
    /// Destination shown in the Control Room sidebar.
    var destination: ControlRoomDestination {
        get { settings.settings.controlRoomDestination }
        set { settings.settings.controlRoomDestination = newValue }
    }

    init() {
        LegacyMigration.runIfNeeded()
        settings = SettingsStore()
        policies = PolicyStore()
        activity = ActivityStore()
        applications = ApplicationStore()
        actions = ApplicationActionService(applications: applications, policies: policies, activity: activity)
        autoQuit = AutoQuitService(applications: applications, policies: policies, settings: settings, session: session, actions: actions, notifier: notifier)
    }

    var classifier: ApplicationClassifier { applications.classifier }

    // MARK: Startup

    func start() {
        let observer = WorkspaceObserver(applications: applications, session: session)
        observer.start()
        self.observer = observer

        applications.onTerminated = { [weak self] id in
            self?.actions.handleTerminated(id)
        }
        applications.onInventoryChange = { [weak self] in
            self?.autoQuit.scheduleEvaluation()
            self?.statusItem?.updateAppearance()
        }
        applications.onSelectionChange = { [weak self] selection in
            guard let self, self.settings.settings.restoreLastSelection else { return }
            self.settings.settings.lastSelectionBundleIDs = SelectionReconciler.persistable(selection, in: self.applications.apps)
        }
        actions.onRunFinished = { [weak self] run in
            self?.autoQuit.runFinished(run)
        }
        policies.onChange = { [weak self] in self?.autoQuit.scheduleEvaluation() }
        session.onChange = { [weak self] in self?.autoQuit.scheduleEvaluation() }
        settings.onChange = { [weak self] old, new in self?.settingsChanged(from: old, to: new) }

        if settings.settings.restoreLastSelection {
            applications.selection = SelectionReconciler.restore(bundleIdentifiers: settings.settings.lastSelectionBundleIDs, in: applications.apps, classifier: classifier)
        }

        shortcuts.onTrigger = { [weak self] action in self?.handleShortcut(action) }
        shortcuts.install()
        shortcuts.apply(settings.settings.shortcuts)

        applyAppearance()
        autoQuit.evaluate()
        Task { await notifier.refreshStatus() }
        DiagnosticLog.info("Quitter started. \(applications.openCount) apps open.")
    }

    private func settingsChanged(from old: AppSettings, to new: AppSettings) {
        if old.shortcuts != new.shortcuts { shortcuts.apply(new.shortcuts) }
        if old.appearance != new.appearance { applyAppearance() }
        if old.showDockIcon != new.showDockIcon { updateActivationPolicy() }
        if old.showMenuBarIcon != new.showMenuBarIcon || old.showMenuBarCount != new.showMenuBarCount {
            statusItem?.updateAppearance()
        }
        if old.autoQuitEnabled != new.autoQuitEnabled || old.autoQuitGraceMinutes != new.autoQuitGraceMinutes {
            DiagnosticLog.info("Auto Quit \(new.autoQuitEnabled ? "on" : "off"), grace \(new.autoQuitGraceMinutes) min.")
            autoQuit.evaluate()
        }
        if old.restoreLastSelection != new.restoreLastSelection, new.restoreLastSelection {
            settings.settings.lastSelectionBundleIDs = SelectionReconciler.persistable(applications.selection, in: applications.apps)
        }
    }

    func applyAppearance() {
        NSApp.appearance = switch settings.settings.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Activation policy

    /// A Dock icon appears while a Quitter window is open (so it takes part in
    /// ⌘-Tab and Mission Control) or when the person asked for one.
    func updateActivationPolicy() {
        let hasWindow = NSApp.windows.contains { window in
            window.isVisible && !(window is NSPanel) && window.styleMask.contains(.titled) && window.level == .normal
        }
        let wantsRegular = settings.settings.showDockIcon || hasWindow
        let desired: NSApplication.ActivationPolicy = wantsRegular ? .regular : .accessory
        if NSApp.activationPolicy() != desired {
            NSApp.setActivationPolicy(desired)
        }
    }

    // MARK: Intents

    /// Starts a bulk action, asking first when that is warranted.
    func request(_ action: QuitAction, targets: [RunningApplication], trigger: ActionTrigger, host: PendingConfirmation.Host) {
        let targets = targets.filter { !$0.isTerminated }
        guard !targets.isEmpty else { return }
        let actionable = (try? ActionPlanner(classifier: classifier, policies: policies.policies)
            .plan(action, targets: targets, trigger: trigger, scope: .bulk).actionableCount) ?? 0
        let descriptor = PrimaryActionDescriptor.resolve(optionHeld: action == .forceQuit)
        let needsForceConfirm = descriptor.requiresConfirmation(targetCount: actionable, confirmSingleForceQuit: settings.settings.confirmSingleForceQuit)
        let needsLargeConfirm = action == .quit && settings.settings.confirmLargeQuit && actionable >= settings.settings.largeQuitThreshold
        if needsForceConfirm || needsLargeConfirm {
            pendingConfirmation = PendingConfirmation(action: action, targets: targets, trigger: trigger, scope: .bulk, host: host)
            return
        }
        actions.performBulk(action, targets: targets, trigger: trigger)
    }

    // MARK: Quit All

    /// Every app Quit All would target: standard and unprotected, sparing the
    /// frontmost app when that preference is on. Keep Open applies later.
    func quitAllTargets() -> [RunningApplication] {
        ActionPlanner(classifier: classifier, policies: policies.policies)
            .quitAllTargets(from: applications.apps,
                            sparing: settings.settings.quitAllSparesFrontmost ? applications.frontmostPID : nil)
    }

    /// How many apps Quit All would actually ask to quit (after Keep Open).
    var quitAllCount: Int {
        let targets = quitAllTargets()
        let plan = try? ActionPlanner(classifier: classifier, policies: policies.policies)
            .plan(.quit, targets: targets, trigger: .popover, scope: .bulk)
        return plan.map { $0.quit.count + $0.hide.count } ?? 0
    }

    /// Quits every app not kept open. Force Quit All always confirms; a normal
    /// Quit All confirms unless the person turned that off.
    func requestQuitAll(force: Bool = false, trigger: ActionTrigger, host: PendingConfirmation.Host) {
        let targets = quitAllTargets()
        guard !targets.isEmpty else { return }
        let action: QuitAction = force ? .forceQuit : .quit
        if force || settings.settings.confirmQuitAll {
            let plan = try? ActionPlanner(classifier: classifier, policies: policies.policies)
                .plan(action, targets: targets, trigger: trigger, scope: .bulk)
            let kept = plan?.skipped.filter { $0.reason == .keptOpen }.count ?? 0
            pendingConfirmation = PendingConfirmation(action: action, targets: targets, trigger: trigger, scope: .bulk,
                                                      host: host, isQuitAll: true, keptOpenCount: kept)
            return
        }
        actions.performBulk(action, targets: targets, trigger: trigger)
    }

    /// Force quit of one explicitly chosen app (context menu, inspector, Needs Attention).
    func requestForceQuit(_ app: RunningApplication, trigger: ActionTrigger, host: PendingConfirmation.Host) {
        if settings.settings.confirmSingleForceQuit {
            pendingConfirmation = PendingConfirmation(action: .forceQuit, targets: [app], trigger: trigger, scope: .individual, host: host)
        } else {
            actions.forceQuit(app, trigger: trigger)
        }
    }

    func confirmPending() {
        guard let pending = pendingConfirmation else { return }
        pendingConfirmation = nil
        if pending.scope == .individual, let app = pending.targets.first {
            switch pending.action {
            case .forceQuit: actions.forceQuit(app, trigger: pending.trigger)
            case .quit: actions.quit(app, trigger: pending.trigger)
            case .hide: actions.hide(app, trigger: pending.trigger)
            }
        } else {
            actions.performBulk(pending.action, targets: pending.targets, trigger: pending.trigger)
        }
    }

    func cancelPending() { pendingConfirmation = nil }

    /// Where a menu command should ask for confirmation: the panel when it has focus.
    var commandHost: PendingConfirmation.Host {
        statusItem?.isPanelKey == true ? .panel : .controlRoom
    }

    /// The selection, or — when nothing is selected — every standard app that
    /// is not protected. Keep Open rules are applied by the planner.
    func selectedOrDefaultTargets() -> [RunningApplication] {
        let selected = applications.selectedApps
        if !selected.isEmpty { return selected }
        return ActionPlanner(classifier: classifier, policies: policies.policies).defaultTargets(from: applications.apps)
    }

    func handleShortcut(_ action: ShortcutAction) {
        DiagnosticLog.info("Shortcut: \(action.rawValue)")
        switch action {
        case .showQuitter:
            statusItem?.togglePanel()
        case .openControlRoom:
            windows.openControlRoom()
        case .quitSelected:
            // Normal quit only; Keep Open rules apply.
            request(.quit, targets: selectedOrDefaultTargets(), trigger: .shortcut, host: .panel)
            statusItem?.showPanel(activating: pendingConfirmation != nil)
        case .quitAll:
            requestQuitAll(trigger: .shortcut, host: .panel)
            statusItem?.showPanel(activating: pendingConfirmation != nil)
        case .hideSelected:
            let targets = applications.selectedApps.isEmpty
                ? applications.listedApps.filter { !$0.isHidden && !$0.isActive }
                : applications.selectedApps
            request(.hide, targets: targets, trigger: .shortcut, host: .panel)
        }
    }

    /// One-click mode: quit immediately, then show what happened.
    func quitFromMenuBarClick() {
        request(.quit, targets: selectedOrDefaultTargets(), trigger: .menuBarClick, host: .panel)
    }

    func completeOnboarding() {
        settings.settings.markOnboardingComplete()
        windows.closeOnboarding()
    }

    func showOnboarding() {
        onboarding.restart()
        windows.openOnboarding()
    }

    func revealLogs() {
        try? FileManager.default.createDirectory(at: Paths.logsDirectory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: Paths.logFile.path) {
            NSWorkspace.shared.activateFileViewerSelecting([Paths.logFile])
        } else {
            NSWorkspace.shared.open(Paths.logsDirectory)
        }
    }

    // MARK: Row helpers

    func status(for app: RunningApplication) -> RowStatus? {
        RowStatusResolver.status(
            for: app,
            pending: actions.pending.contains(app.id),
            needsAttention: actions.attention[app.id] != nil,
            classifier: classifier,
            policies: policies.policies
        )
    }

    func icon(for app: RunningApplication) -> NSImage {
        icons.icon(pid: app.pid, bundleURL: app.bundleURL)
    }
}
