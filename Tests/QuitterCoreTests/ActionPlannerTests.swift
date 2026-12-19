import Foundation
import Testing
@testable import QuitterCore

@Suite("Action planning")
struct ActionPlannerTests {
    func planner(keepOpen: [String: KeepOpenBehavior] = [:]) -> ActionPlanner {
        var rules: [String: KeepOpenRule] = [:]
        for (id, behavior) in keepOpen {
            rules[id] = KeepOpenRule(bundleIdentifier: id, displayName: id, bundlePath: nil, behavior: behavior)
        }
        return ActionPlanner(classifier: Fake.classifier, policies: PolicySet(keepOpen: rules))
    }

    @Test func bulkQuitRespectsKeepOpenAndProtection() throws {
        let p = planner(keepOpen: ["com.example.editor": .keepRunning])
        let plan = try p.plan(.quit, targets: [Fake.notes, Fake.editor, Fake.finder, Fake.browser], trigger: .popover, scope: .bulk)
        #expect(plan.quit.map(\.name) == ["Notes Pad", "Browser"])
        #expect(plan.hide.isEmpty)
        #expect(plan.skipped.map(\.reason) == [.keptOpen, .protected])
    }

    @Test func hideInsteadTurnsQuitIntoHide() throws {
        let p = planner(keepOpen: ["com.example.editor": .hideInstead])
        let plan = try p.plan(.quit, targets: [Fake.notes, Fake.editor], trigger: .controlRoom, scope: .bulk)
        #expect(plan.quit.map(\.name) == ["Notes Pad"])
        #expect(plan.hide.map(\.name) == ["Editor"])
        #expect(plan.skipped.isEmpty)
    }

    @Test func hideInsteadAlsoAppliesToBulkForceQuit() throws {
        let p = planner(keepOpen: ["com.example.editor": .hideInstead])
        let plan = try p.plan(.forceQuit, targets: [Fake.notes, Fake.editor], trigger: .popover, scope: .bulk)
        #expect(plan.forceQuit.map(\.name) == ["Notes Pad"])
        #expect(plan.hide.map(\.name) == ["Editor"])
    }

    @Test func individualRequestOverridesKeepOpenButNeverProtection() throws {
        let p = planner(keepOpen: ["com.example.editor": .keepRunning])
        let plan = try p.plan(.quit, targets: [Fake.editor], trigger: .popover, scope: .individual)
        #expect(plan.quit.map(\.name) == ["Editor"])

        let finderPlan = try p.plan(.forceQuit, targets: [Fake.finder], trigger: .popover, scope: .individual)
        #expect(finderPlan.isEmpty)
        #expect(finderPlan.skipped.first?.reason == .protected)
    }

    @Test func quitterCanNeverTargetItself() throws {
        let p = planner()
        for action in QuitAction.allCases {
            for scope in [RequestScope.bulk, .individual] {
                let plan = try p.plan(action, targets: [Fake.quitter], trigger: .shortcut, scope: scope)
                #expect(plan.isEmpty, "\(action) \(scope)")
                #expect(plan.skipped.first?.reason == .isQuitter)
            }
        }
        #expect(p.defaultTargets(from: [Fake.quitter, Fake.notes]).map(\.name) == ["Notes Pad"])
    }

    @Test func automationCanNeverForceQuit() {
        let p = planner()
        #expect(throws: ActionPlanError.forceQuitNotAllowedForAutomation) {
            try p.plan(.forceQuit, targets: [Fake.notes], trigger: .automation, scope: .individual)
        }
    }

    @Test func automationAppliesKeepOpenEvenForSingleTargets() throws {
        let p = planner(keepOpen: ["com.example.editor": .keepRunning])
        let plan = try p.plan(.quit, targets: [Fake.editor], trigger: .automation, scope: .individual)
        #expect(plan.isEmpty)
        #expect(plan.skipped.first?.reason == .keptOpen)
    }

    @Test func duplicatesAndTerminatedAppsAreHandled() throws {
        var gone = Fake.editor
        gone.isTerminated = true
        let plan = try planner().plan(.quit, targets: [Fake.notes, Fake.notes, gone], trigger: .popover, scope: .bulk)
        #expect(plan.quit.count == 1)
        #expect(plan.skipped.map(\.reason) == [.notRunning])
    }

    @Test func twoProcessesSharingABundleIdentifierAreBothTargeted() throws {
        let first = Fake.app("Twin", pid: 301)
        let second = Fake.app("Twin", pid: 302)
        let plan = try planner().plan(.quit, targets: [first, second], trigger: .popover, scope: .bulk)
        #expect(plan.quit.map(\.pid) == [301, 302])
    }

    @Test func hideSkipsWindowlessApps() throws {
        let plan = try planner().plan(.hide, targets: [Fake.notes, Fake.menuUtility, Fake.finder], trigger: .popover, scope: .bulk)
        #expect(plan.hide.map(\.name) == ["Notes Pad", "Finder"])
        #expect(plan.skipped.map(\.reason) == [.cannotHide])
    }

    @Test func excludedProcessesAreNeverQuit() throws {
        let plan = try planner().plan(.quit, targets: [Fake.daemon, Fake.appleAgent, Fake.dock], trigger: .popover, scope: .individual)
        #expect(plan.isEmpty)
    }

    @Test func quitAllTargetsSpareTheFrontmostAppWhenAsked() throws {
        let apps = [Fake.notes, Fake.editor, Fake.finder, Fake.quitter, Fake.menuUtility]
        let p = planner(keepOpen: ["com.example.editor": .keepRunning])
        #expect(p.quitAllTargets(from: apps).map(\.name) == ["Notes Pad", "Editor"])
        #expect(p.quitAllTargets(from: apps, sparing: Fake.notes.pid).map(\.name) == ["Editor"])
        // Keep Open still applies when the plan is made.
        let plan = try p.plan(.quit, targets: p.quitAllTargets(from: apps), trigger: .popover, scope: .bulk)
        #expect(plan.quit.map(\.name) == ["Notes Pad"])
        #expect(plan.skipped.map(\.reason) == [.keptOpen])
    }

    @Test func defaultTargetsAreStandardUnprotectedApps() {
        let apps = [Fake.notes, Fake.finder, Fake.menuUtility, Fake.quitter, Fake.browser]
        #expect(planner().defaultTargets(from: apps).map(\.name) == ["Notes Pad", "Browser"])
    }
}
