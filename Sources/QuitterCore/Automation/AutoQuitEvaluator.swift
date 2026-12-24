import Foundation

/// The live facts Auto Quit needs to make a decision.
public struct AutoQuitContext: Sendable {
    public var now: Date
    /// The master switch. Off by default; only the person can turn it on.
    public var masterEnabled: Bool
    /// False while the Mac is asleep, the screens are asleep, or the session is locked or switched out.
    public var isSessionActive: Bool
    /// When the session last became active: Quitter launch (login), wake, or unlock.
    public var sessionActiveSince: Date
    /// Quiet period after `sessionActiveSince` during which nothing is quit.
    public var graceInterval: TimeInterval
    public var frontmostPID: Int32?

    public init(now: Date, masterEnabled: Bool, isSessionActive: Bool, sessionActiveSince: Date, graceInterval: TimeInterval, frontmostPID: Int32?) {
        self.now = now
        self.masterEnabled = masterEnabled
        self.isSessionActive = isSessionActive
        self.sessionActiveSince = sessionActiveSince
        self.graceInterval = graceInterval
        self.frontmostPID = frontmostPID
    }

    public var graceEnds: Date { sessionActiveSince.addingTimeInterval(graceInterval) }
}

public enum AutoQuitPause: Equatable, Sendable {
    case off
    case sessionInactive
    case grace(until: Date)
}

public struct AutoQuitDue: Sendable, Equatable {
    public var app: RunningApplication
    /// `.quit`, or `.hide` for apps whose Keep Open rule says "Hide instead". Never `.forceQuit`.
    public var action: QuitAction
    public var idleSince: Date
}

public struct AutoQuitEvaluation: Sendable, Equatable {
    public var due: [AutoQuitDue] = []
    /// When to evaluate next. `nil` means "only when something changes".
    public var nextCheck: Date?
    public var pause: AutoQuitPause?
    /// Per-rule deadlines for display, keyed by process identity.
    public var deadlines: [ApplicationIdentity: Date] = [:]

    public init(due: [AutoQuitDue] = [], nextCheck: Date? = nil, pause: AutoQuitPause? = nil, deadlines: [ApplicationIdentity: Date] = [:]) {
        self.due = due
        self.nextCheck = nextCheck
        self.pause = pause
        self.deadlines = deadlines
    }
}

/// Pure inactivity math for Auto Quit. The service schedules a single timer for
/// `nextCheck` instead of polling.
///
/// Idle time only accrues while the session is active: time asleep or locked
/// does not count, so returning to the Mac never triggers a burst of quits.
public enum AutoQuitEvaluator {
    public static func idleBaseline(
        for app: RunningApplication,
        lastActive: Date?,
        sessionActiveSince: Date
    ) -> Date {
        let observed = lastActive ?? app.launchDate ?? sessionActiveSince
        return max(observed, sessionActiveSince)
    }

    /// Asked again right before each request goes out. Requests are spaced apart, so the person may
    /// have switched to the app since the decision was made at `decidedAt`.
    public static func isStillIdle(_ id: ApplicationIdentity, decidedAt: Date, lastActive: Date?, frontmostPID: Int32?) -> Bool {
        if id.pid == frontmostPID { return false }
        guard let lastActive else { return true }
        return lastActive <= decidedAt
    }

    public static func evaluate(
        apps: [RunningApplication],
        policies: PolicySet,
        lastActive: [ApplicationIdentity: Date],
        declined: Set<ApplicationIdentity>,
        inFlight: Set<ApplicationIdentity>,
        context: AutoQuitContext,
        classifier: ApplicationClassifier
    ) -> AutoQuitEvaluation {
        var result = AutoQuitEvaluation()
        guard context.masterEnabled else {
            result.pause = .off
            return result
        }
        guard context.isSessionActive else {
            result.pause = .sessionInactive
            return result
        }

        let inGrace = context.now < context.graceEnds
        if inGrace { result.pause = .grace(until: context.graceEnds) }

        var next: Date? = inGrace ? context.graceEnds : nil
        for app in apps {
            guard let rule = policies.autoQuitRule(for: app), rule.isEnabled else { continue }
            guard !classifier.isSelf(app),
                  classifier.protection(of: app) == nil,
                  classifier.visibility(of: app) != .excluded,
                  !app.isTerminated
            else { continue }
            // Never the app in front of the person.
            if app.isActive || app.pid == context.frontmostPID { continue }
            // A declined quit is left alone until the app is used again.
            if declined.contains(app.id) || inFlight.contains(app.id) { continue }

            var action = QuitAction.quit
            if let keep = policies.keepOpenRule(for: app) {
                guard keep.behavior == .hideInstead, !app.isHidden, classifier.canHide(app) else { continue }
                action = .hide
            }

            let baseline = idleBaseline(for: app, lastActive: lastActive[app.id], sessionActiveSince: context.sessionActiveSince)
            let deadline = baseline.addingTimeInterval(rule.idleInterval)
            result.deadlines[app.id] = max(deadline, context.graceEnds)

            if context.now >= deadline {
                if !inGrace {
                    result.due.append(AutoQuitDue(app: app, action: action, idleSince: baseline))
                }
            } else {
                next = min(next ?? deadline, deadline)
            }
        }
        result.nextCheck = next
        return result
    }
}
