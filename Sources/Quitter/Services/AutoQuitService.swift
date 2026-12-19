import Foundation
import Observation
import QuitterCore

/// Optional inactivity-based quitting for apps the person opted in.
///
/// Event driven: it evaluates when apps, rules, settings, or session state
/// change, and otherwise sleeps until the single earliest deadline. It uses
/// normal quit (or hide for "Hide instead" rules) and never force quits. A quit
/// that is declined is recorded and left alone until the app is used again.
@Observable
final class AutoQuitService {
    private(set) var evaluation = AutoQuitEvaluation()
    /// Processes whose automated quit was declined, with when it happened.
    private(set) var declined: [ApplicationIdentity: Date] = [:]
    private(set) var lastAction: Date?

    @ObservationIgnored private let applications: ApplicationStore
    @ObservationIgnored private let policies: PolicyStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let session: SessionStateService
    @ObservationIgnored private let actions: ApplicationActionService
    @ObservationIgnored private let notifier: NotificationService
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var evaluationScheduled = false

    init(applications: ApplicationStore, policies: PolicyStore, settings: SettingsStore, session: SessionStateService, actions: ApplicationActionService, notifier: NotificationService) {
        self.applications = applications
        self.policies = policies
        self.settings = settings
        self.session = session
        self.actions = actions
        self.notifier = notifier
    }

    var isEnabled: Bool { settings.settings.autoQuitEnabled }

    /// A short, honest status line for the UI, or nil when there is nothing to say.
    var statusLine: String? {
        switch evaluation.pause {
        case .off: return nil
        case .sessionInactive: return "Auto Quit is paused while your Mac is locked or asleep"
        case .grace(let until):
            let time = until.formatted(date: .omitted, time: .shortened)
            switch session.lastResumeReason {
            case .launch: return "Auto Quit starts at \(time)"
            case .wake: return "Auto Quit is paused after wake until \(time)"
            case .unlock: return "Auto Quit is paused after unlock until \(time)"
            }
        case nil:
            return nil
        }
    }

    func deadline(for id: ApplicationIdentity) -> Date? { evaluation.deadlines[id] }

    func isDeclined(_ id: ApplicationIdentity) -> Bool { declined[id] != nil }

    /// Coalesces evaluation requests from rapid events.
    func scheduleEvaluation() {
        guard !evaluationScheduled else { return }
        evaluationScheduled = true
        Task { @MainActor [weak self] in
            await Task.yield()
            guard let self else { return }
            self.evaluationScheduled = false
            self.evaluate()
        }
    }

    func evaluate() {
        // An app that has been used again since its quit was declined is eligible again.
        for (id, date) in declined {
            if let used = applications.lastActive[id], used > date { declined[id] = nil }
            if applications.app(for: id) == nil { declined[id] = nil }
        }

        let context = AutoQuitContext(
            now: .now,
            masterEnabled: settings.settings.autoQuitEnabled,
            isSessionActive: session.isActive,
            sessionActiveSince: session.activeSince,
            graceInterval: TimeInterval(settings.settings.autoQuitGraceMinutes * 60),
            frontmostPID: applications.frontmostPID
        )
        let result = AutoQuitEvaluator.evaluate(
            apps: applications.apps,
            policies: policies.policies,
            lastActive: applications.lastActive,
            declined: Set(declined.keys),
            inFlight: actions.inFlight,
            context: context,
            classifier: applications.classifier
        )
        if result != evaluation { evaluation = result }

        if !result.due.isEmpty {
            lastAction = .now
            let names = result.due.map(\.app.displayName).joined(separator: ", ")
            DiagnosticLog.info("Auto Quit: asking to quit \(names).")
            // The planner turns "Hide instead" rules into hides. Never force quit.
            actions.performInBackground(.quit, targets: result.due.map(\.app), trigger: .automation)
        }
        schedule(result.nextCheck)
    }

    /// Records declined automated quits so they are not retried in a loop.
    func runFinished(_ run: ActionRun) {
        guard run.trigger == .automation else { return }
        let failed = run.attentionItems
        guard !failed.isEmpty else { return }
        for item in failed { declined[item.id] = .now }
        let names = failed.map(\.app.displayName)
        DiagnosticLog.info("Auto Quit: \(names.joined(separator: ", ")) stayed open; will not retry until used again.")
        if settings.settings.notifyAutomationFailures {
            notifier.notifyAutomationDeclined(appNames: names)
        }
        scheduleEvaluation()
    }

    private func schedule(_ date: Date?) {
        timer?.cancel()
        timer = nil
        guard let date else { return }
        let delay = max(date.timeIntervalSinceNow, 0) + 0.5
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(min(5, delay * 0.05 + 0.5)))
            guard !Task.isCancelled else { return }
            self?.evaluate()
        }
    }
}
