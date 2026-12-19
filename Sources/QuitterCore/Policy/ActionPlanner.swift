import Foundation

/// An app left out of an action, and why.
public struct SkippedTarget: Sendable, Hashable {
    public var app: RunningApplication
    public var reason: SkipReason

    public init(app: RunningApplication, reason: SkipReason) {
        self.app = app
        self.reason = reason
    }
}

/// The resolved work for one request, in the order the targets were given.
public struct ActionPlan: Sendable, Equatable {
    public var quit: [RunningApplication] = []
    public var forceQuit: [RunningApplication] = []
    public var hide: [RunningApplication] = []
    public var skipped: [SkippedTarget] = []

    public init() {}

    public var actionableCount: Int { quit.count + forceQuit.count + hide.count }
    public var isEmpty: Bool { actionableCount == 0 }
}

public enum ActionPlanError: Error, Equatable, Sendable {
    /// Automation may only ever use a normal quit or a hide.
    case forceQuitNotAllowedForAutomation
}

/// Turns "do X to these apps" into a safe, explicit plan.
///
/// 1. De-duplicate targets.
/// 2. Drop Quitter, protected processes, and apps that already quit.
/// 3. Apply Keep Open rules to bulk and automated requests
///    (keep running → skipped, hide instead → hidden).
/// 4. Refuse force quit from automation outright.
public struct ActionPlanner: Sendable {
    public let classifier: ApplicationClassifier
    public let policies: PolicySet

    public init(classifier: ApplicationClassifier, policies: PolicySet) {
        self.classifier = classifier
        self.policies = policies
    }

    public func plan(
        _ action: QuitAction,
        targets: [RunningApplication],
        trigger: ActionTrigger,
        scope: RequestScope
    ) throws(ActionPlanError) -> ActionPlan {
        if trigger == .automation && action == .forceQuit {
            throw .forceQuitNotAllowedForAutomation
        }

        var plan = ActionPlan()
        var seen = Set<ApplicationIdentity>()
        let appliesKeepOpen = scope == .bulk || trigger == .automation

        for app in targets where seen.insert(app.id).inserted {
            if classifier.isSelf(app) {
                plan.skipped.append(.init(app: app, reason: .isQuitter))
                continue
            }
            if app.isTerminated {
                plan.skipped.append(.init(app: app, reason: .notRunning))
                continue
            }

            switch action {
            case .hide:
                if classifier.canHide(app) {
                    plan.hide.append(app)
                } else {
                    plan.skipped.append(.init(app: app, reason: .cannotHide))
                }

            case .quit, .forceQuit:
                if classifier.protection(of: app) != nil {
                    plan.skipped.append(.init(app: app, reason: .protected))
                    continue
                }
                if classifier.visibility(of: app) == .excluded {
                    plan.skipped.append(.init(app: app, reason: .notEligible))
                    continue
                }
                if appliesKeepOpen, let rule = policies.keepOpenRule(for: app) {
                    switch rule.behavior {
                    case .keepRunning:
                        plan.skipped.append(.init(app: app, reason: .keptOpen))
                    case .hideInstead:
                        if classifier.canHide(app) {
                            plan.hide.append(app)
                        } else {
                            plan.skipped.append(.init(app: app, reason: .keptOpen))
                        }
                    }
                    continue
                }
                if action == .quit {
                    plan.quit.append(app)
                } else {
                    plan.forceQuit.append(app)
                }
            }
        }
        return plan
    }

    /// The apps a shortcut or one-click quit acts on when nothing is selected:
    /// every standard, unprotected app. Keep Open rules are applied later by `plan`.
    public func defaultTargets(from apps: [RunningApplication]) -> [RunningApplication] {
        apps.filter { classifier.visibility(of: $0) == .standard && classifier.protection(of: $0) == nil }
    }

    /// Targets for Quit All: every standard, unprotected app, optionally sparing
    /// the app in front. Keep Open rules are applied later by `plan`.
    public func quitAllTargets(from apps: [RunningApplication], sparing frontmostPID: Int32? = nil) -> [RunningApplication] {
        defaultTargets(from: apps).filter { app in
            guard let frontmostPID else { return true }
            return app.pid != frontmostPID
        }
    }
}
