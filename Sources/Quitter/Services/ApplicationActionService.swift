import AppKit
import Observation
import QuitterCore

/// Performs quit, hide, activate, and force quit through the public
/// `NSRunningApplication` API, then reports what actually happened.
///
/// - Normal quit uses `terminate()`, so every app can show its own save dialog.
/// - A declined or slow quit becomes "Needs Attention". It is never escalated
///   to force quit automatically.
/// - Force quit uses `forceTerminate()` and only ever follows explicit intent.
@Observable
final class ApplicationActionService {
    /// The bulk run shown on the action surface.
    private(set) var bulkRun: ActionRun?
    /// Apps with a quit request in flight.
    private(set) var pending: Set<ApplicationIdentity> = []
    /// Apps that did not quit when asked, with a human explanation.
    private(set) var attention: [ApplicationIdentity: String] = [:]

    var isBulkBusy: Bool { bulkRun?.isRunning ?? false }

    /// Every app that is part of an unfinished run, including ones whose
    /// request has not been sent yet. Auto Quit never targets these.
    var inFlight: Set<ApplicationIdentity> {
        var ids = pending
        for run in recentRuns where run.isRunning {
            for item in run.items where item.state == .waiting || item.state == .requested { ids.insert(item.id) }
        }
        return ids
    }

    @ObservationIgnored private var recentRuns: [ActionRun] = []
    @ObservationIgnored private let applications: ApplicationStore
    @ObservationIgnored private let policies: PolicyStore
    @ObservationIgnored private let activity: ActivityStore
    @ObservationIgnored var onRunFinished: ((ActionRun) -> Void)?
    /// QA-mode interlock: when set, only these bundle identifiers can be acted on.
    @ObservationIgnored var qaAllowList: Set<String>?

    private func isAllowed(_ app: RunningApplication) -> Bool {
        guard let allow = qaAllowList else { return true }
        let allowed = app.bundleIdentifier.map(allow.contains) ?? false
        if !allowed { DiagnosticLog.error("QA interlock blocked an action on \(app.displayName).") }
        return allowed
    }

    /// How long to wait before a normal quit is shown as Needs Attention.
    @ObservationIgnored var quitTimeout: Duration = .seconds(10)
    @ObservationIgnored var forceQuitTimeout: Duration = .seconds(4)
    @ObservationIgnored var hideTimeout: Duration = .seconds(2)
    /// Spacing between quit requests: save dialogs arrive one at a time, and
    /// requests not yet sent can be cancelled.
    @ObservationIgnored var submissionSpacing: Duration = .milliseconds(150)

    init(applications: ApplicationStore, policies: PolicyStore, activity: ActivityStore) {
        self.applications = applications
        self.policies = policies
        self.activity = activity
    }

    private var planner: ActionPlanner {
        ActionPlanner(classifier: applications.classifier, policies: policies.policies)
    }

    // MARK: Bulk

    /// Plans and starts a bulk action. Returns nil when another bulk action is
    /// still resolving (conflicting actions are serialized) or planning refused.
    @discardableResult
    func performBulk(_ action: QuitAction, targets: [RunningApplication], trigger: ActionTrigger) -> ActionRun? {
        guard !isBulkBusy else {
            DiagnosticLog.info("Ignored \(action.rawValue) from \(trigger.rawValue): another action is still resolving.")
            return nil
        }
        guard let run = makeRun(action, targets: targets, trigger: trigger, scope: .bulk) else { return nil }
        bulkRun = run
        start(run)
        return run
    }

    /// Runs an action without taking over the action surface (used by Auto Quit).
    @discardableResult
    func performInBackground(_ action: QuitAction, targets: [RunningApplication], trigger: ActionTrigger) -> ActionRun? {
        guard let run = makeRun(action, targets: targets, trigger: trigger, scope: .bulk) else { return nil }
        start(run)
        return run
    }

    /// Stops sending requests that have not gone out yet.
    func cancelBulk() {
        bulkRun?.cancelRequested = true
    }

    /// Clears the result from the action surface. Needs Attention rows stay marked.
    func dismissResult() {
        guard let run = bulkRun, !run.isRunning else { return }
        bulkRun = nil
    }

    // MARK: Individual

    @discardableResult
    func quit(_ app: RunningApplication, trigger: ActionTrigger) -> ActionRun? {
        runIndividual(.quit, app: app, trigger: trigger)
    }

    @discardableResult
    func forceQuit(_ app: RunningApplication, trigger: ActionTrigger) -> ActionRun? {
        guard trigger != .automation else { return nil } // Automation never force quits.
        return runIndividual(.forceQuit, app: app, trigger: trigger)
    }

    @discardableResult
    func hide(_ app: RunningApplication, trigger: ActionTrigger) -> ActionRun? {
        runIndividual(.hide, app: app, trigger: trigger)
    }

    func unhide(_ app: RunningApplication) {
        guard isAllowed(app), let handle = applications.handle(for: app.id) else { return }
        _ = handle.unhide()
        applications.scheduleRefresh()
    }

    /// Brings an app forward, unhiding it first.
    func activate(_ app: RunningApplication) {
        guard isAllowed(app) else { return }
        guard let handle = applications.handle(for: app.id), !handle.isTerminated else {
            applications.scheduleRefresh()
            return
        }
        if handle.isHidden { _ = handle.unhide() }
        NSApp.yieldActivation(to: handle)
        if !handle.activate(options: [.activateAllWindows]) {
            DiagnosticLog.info("macOS declined to bring \(app.displayName) forward.")
        }
    }

    func revealInFinder(_ app: RunningApplication) {
        guard let url = app.bundleURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Forget the Needs Attention mark without acting (the app keeps running).
    func clearAttention(_ id: ApplicationIdentity) {
        attention[id] = nil
    }

    @discardableResult
    private func runIndividual(_ action: QuitAction, app: RunningApplication, trigger: ActionTrigger) -> ActionRun? {
        guard !pending.contains(app.id) || action == .forceQuit else { return nil }
        guard let run = makeRun(action, targets: [app], trigger: trigger, scope: trigger == .automation ? .bulk : .individual) else { return nil }
        start(run)
        return run
    }

    // MARK: Engine

    private func makeRun(_ action: QuitAction, targets: [RunningApplication], trigger: ActionTrigger, scope: RequestScope) -> ActionRun? {
        let plan: ActionPlan
        do {
            plan = try planner.plan(action, targets: targets, trigger: trigger, scope: scope)
        } catch {
            DiagnosticLog.error("Refused \(action.rawValue) from \(trigger.rawValue): \(error).")
            return nil
        }
        var kinds: [ApplicationIdentity: QuitAction] = [:]
        plan.quit.forEach { kinds[$0.id] = .quit }
        plan.forceQuit.forEach { kinds[$0.id] = .forceQuit }
        plan.hide.forEach { kinds[$0.id] = .hide }
        var skipped: [ApplicationIdentity: SkipReason] = [:]
        plan.skipped.forEach { skipped[$0.app.id] = $0.reason }

        var seen = Set<ApplicationIdentity>()
        let items: [ActionRun.Item] = targets.compactMap { app in
            guard seen.insert(app.id).inserted else { return nil }
            if let kind = kinds[app.id] {
                return ActionRun.Item(app: app, kind: kind, state: .waiting)
            }
            return ActionRun.Item(app: app, kind: action, state: .done(.skipped, skipped[app.id] ?? .notEligible))
        }
        guard !items.isEmpty else { return nil }
        return ActionRun(action: action, trigger: trigger, scope: scope, items: items)
    }

    private func start(_ run: ActionRun) {
        recentRuns.append(run)
        if recentRuns.count > 12 { recentRuns.removeFirst(recentRuns.count - 12) }
        DiagnosticLog.info("\(run.action.rawValue) from \(run.trigger.rawValue): \(run.items.map { $0.app.displayName }.joined(separator: ", "))")
        Task { await execute(run) }
    }

    private func execute(_ run: ActionRun) async {
        // 1. Submit requests in order, honoring cancellation of unsent ones.
        let queued = run.items.filter { $0.state == .waiting }
        for (offset, item) in queued.enumerated() {
            if run.cancelRequested {
                for rest in queued[offset...] where run.item(rest.id)?.state == .waiting {
                    run.update(rest.id, to: .done(.cancelled, nil))
                }
                break
            }
            submit(item, in: run)
            let isLast = offset == queued.count - 1
            if !isLast, item.kind != .hide {
                try? await Task.sleep(for: submissionSpacing)
            }
        }

        // 2. Observe actual termination until everything resolves or time runs out.
        run.phase = .waiting
        let usesForce = run.items.contains { $0.kind == .forceQuit }
        let onlyHides = run.outstanding.allSatisfy { $0.kind == .hide }
        let deadline = ContinuousClock.now + (onlyHides ? hideTimeout : (usesForce ? forceQuitTimeout : quitTimeout))
        while !run.outstanding.isEmpty, ContinuousClock.now < deadline {
            resolveObserved(run)
            if run.outstanding.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(150))
        }
        resolveObserved(run)

        // 3. Anything still running needs the person's attention.
        for item in run.outstanding {
            if item.kind == .hide {
                run.update(item.id, to: .done(.failed, nil))
                attention[item.id] = "macOS didn’t hide it."
                DiagnosticLog.error("\(item.app.displayName) didn’t hide.")
                continue
            }
            run.update(item.id, to: .done(.stillRunning, nil))
            pending.remove(item.id)
            attention[item.id] = item.kind == .forceQuit
                ? "Still running after Force Quit. macOS may be protecting it."
                : "Didn’t quit. It may be showing a save dialog or declined the request."
        }

        run.phase = .finished
        applications.scheduleRefresh()
        activity.record(run.activitySession())
        DiagnosticLog.info("Finished \(run.action.rawValue): \(run.summary.phrases.joined(separator: ", "))")
        onRunFinished?(run)
    }

    /// Settles requested items whose outcome can already be observed.
    private func resolveObserved(_ run: ActionRun) {
        for item in run.outstanding {
            let handle = applications.handle(for: item.id)
            if item.kind == .hide {
                if handle?.isHidden == true { run.update(item.id, to: .done(.hidden, nil)) }
                else if handle == nil || handle?.isTerminated == true { run.update(item.id, to: .done(.skipped, .notRunning)) }
            } else if handle?.isTerminated ?? true {
                markClosed(item.id, in: run)
            }
        }
    }

    private func submit(_ item: ActionRun.Item, in run: ActionRun) {
        guard isAllowed(item.app) else {
            run.update(item.id, to: .done(.skipped, .notEligible))
            return
        }
        guard let handle = applications.handle(for: item.id), !handle.isTerminated else {
            run.update(item.id, to: .done(.skipped, .notRunning))
            return
        }
        if run.trigger == .automation,
           !AutoQuitEvaluator.isStillIdle(item.id, decidedAt: run.startedAt, lastActive: applications.lastActive[item.id],
                                          frontmostPID: applications.frontmostPID) {
            DiagnosticLog.info("Auto Quit: \(item.app.displayName) is in use again; left open.")
            run.update(item.id, to: .done(.skipped, .notEligible))
            return
        }
        switch item.kind {
        case .hide:
            // The return value only says whether the request was delivered;
            // the outcome is decided by observing `isHidden` while waiting.
            if !handle.hide() && !handle.isHidden {
                DiagnosticLog.info("Hide request for \(item.app.displayName) reported as not delivered; checking the result.")
            }
            run.update(item.id, to: .requested)
            attention[item.id] = nil
        case .quit, .forceQuit:
            let sent = item.kind == .forceQuit ? handle.forceTerminate() : handle.terminate()
            if sent {
                run.update(item.id, to: .requested)
                pending.insert(item.id)
                attention[item.id] = nil
            } else {
                run.update(item.id, to: .done(.failed, nil))
                attention[item.id] = item.kind == .forceQuit
                    ? "macOS refused the Force Quit request."
                    : "macOS couldn’t deliver the quit request."
                DiagnosticLog.error("\(item.kind.rawValue) request for \(item.app.displayName) was not delivered.")
            }
        }
    }

    private func markClosed(_ id: ApplicationIdentity, in run: ActionRun) {
        guard let item = run.item(id) else { return }
        run.update(id, to: .done(item.kind == .forceQuit ? .forceQuit : .quit, nil))
        pending.remove(id)
        attention[id] = nil
    }

    /// Called by the store when a process disappears. Updates any run that was
    /// waiting on it — including finished runs, so a quit that completes after
    /// the person saves their work is reported truthfully.
    func handleTerminated(_ id: ApplicationIdentity) {
        pending.remove(id)
        attention[id] = nil
        // The most recent request still waiting on this app is what closed it.
        let closer = recentRuns.last { $0.item(id)?.state == .requested }?.item(id)?.kind ?? .quit
        for run in recentRuns {
            guard let item = run.item(id), item.kind != .hide else { continue }
            switch item.state {
            case .requested:
                markClosed(id, in: run)
            case .done(.stillRunning, _), .done(.failed, _):
                // An earlier request that had stalled: record how the app actually closed.
                run.update(id, to: .done(closer == .forceQuit ? .forceQuit : .quit, nil))
                if run.phase == .finished { activity.record(run.activitySession()) }
            default:
                break
            }
        }
    }
}
