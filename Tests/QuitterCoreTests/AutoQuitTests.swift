import Foundation
import Testing
@testable import QuitterCore

@Suite("Auto Quit")
struct AutoQuitTests {
    let start = Fake.epoch
    let minute: TimeInterval = 60

    func policies(_ rules: [(String, Int)], keepOpen: [String: KeepOpenBehavior] = [:], enabled: Bool = true) -> PolicySet {
        var set = PolicySet()
        for (id, minutes) in rules {
            set.autoQuit[id] = AutoQuitRule(bundleIdentifier: id, displayName: id, bundlePath: nil, idleMinutes: minutes, isEnabled: enabled)
        }
        for (id, b) in keepOpen {
            set.keepOpen[id] = KeepOpenRule(bundleIdentifier: id, displayName: id, bundlePath: nil, behavior: b)
        }
        return set
    }

    func context(at offset: TimeInterval, master: Bool = true, active: Bool = true, since: TimeInterval = 0, grace: TimeInterval = 0, front: Int32? = nil) -> AutoQuitContext {
        AutoQuitContext(now: start.addingTimeInterval(offset), masterEnabled: master, isSessionActive: active,
                        sessionActiveSince: start.addingTimeInterval(since), graceInterval: grace, frontmostPID: front)
    }

    func evaluate(_ apps: [RunningApplication], _ p: PolicySet, _ ctx: AutoQuitContext, last: [ApplicationIdentity: Date] = [:], declined: Set<ApplicationIdentity> = []) -> AutoQuitEvaluation {
        AutoQuitEvaluator.evaluate(apps: apps, policies: p, lastActive: last, declined: declined, inFlight: [], context: ctx, classifier: Fake.classifier)
    }

    @Test func offByDefault() {
        #expect(AppSettings().autoQuitEnabled == false)
        let r = evaluate([Fake.notes], policies([("com.example.notespad", 15)]), context(at: 10 * 3600, master: false))
        #expect(r.due.isEmpty)
        #expect(r.pause == .off)
        #expect(r.nextCheck == nil)
    }

    @Test func quitsOnlyAfterTheIdleInterval() {
        let p = policies([("com.example.notespad", 30)])
        let last = [Fake.notes.id: start]
        let early = evaluate([Fake.notes], p, context(at: 29 * minute), last: last)
        #expect(early.due.isEmpty)
        #expect(early.nextCheck == start.addingTimeInterval(30 * minute))

        let due = evaluate([Fake.notes], p, context(at: 30 * minute), last: last)
        #expect(due.due.map(\.app.name) == ["Notes Pad"])
        #expect(due.due.first?.action == .quit)
    }

    @Test func activationResetsTheClock() {
        let p = policies([("com.example.notespad", 30)])
        let r = evaluate([Fake.notes], p, context(at: 40 * minute), last: [Fake.notes.id: start.addingTimeInterval(20 * minute)])
        #expect(r.due.isEmpty)
        #expect(r.nextCheck == start.addingTimeInterval(50 * minute))
    }

    @Test func neverQuitsTheFrontmostApp() {
        let p = policies([("com.example.notespad", 1)])
        var front = Fake.notes
        front.isActive = true
        #expect(evaluate([front], p, context(at: 3600)).due.isEmpty)
        #expect(evaluate([Fake.notes], p, context(at: 3600, front: Fake.notes.pid)).due.isEmpty)
    }

    @Test func neverQuitsQuitterOrProtectedApps() {
        let p = policies([(Fake.selfBundleID, 1), ("com.apple.finder", 1)])
        #expect(evaluate([Fake.quitter, Fake.finder], p, context(at: 3600)).due.isEmpty)
    }

    @Test func disabledRulesAreIgnored() {
        let p = policies([("com.example.notespad", 1)], enabled: false)
        #expect(evaluate([Fake.notes], p, context(at: 3600)).due.isEmpty)
    }

    @Test func pausedWhileAsleepOrLocked() {
        let p = policies([("com.example.notespad", 1)])
        let r = evaluate([Fake.notes], p, context(at: 3600, active: false))
        #expect(r.due.isEmpty)
        #expect(r.pause == .sessionInactive)
    }

    @Test func graceAfterWakeHoldsEverything() {
        let p = policies([("com.example.notespad", 1)])
        // Woke at 60 min with a 5 minute grace; the app has been idle since launch.
        let during = evaluate([Fake.notes], p, context(at: 62 * minute, since: 60 * minute, grace: 5 * minute))
        #expect(during.due.isEmpty)
        #expect(during.pause == .grace(until: start.addingTimeInterval(65 * minute)))
        #expect(during.nextCheck == start.addingTimeInterval(65 * minute))

        let after = evaluate([Fake.notes], p, context(at: 65 * minute, since: 60 * minute, grace: 5 * minute))
        #expect(after.due.count == 1)
        #expect(after.pause == nil)
    }

    @Test func sleepTimeDoesNotCountAsIdle() {
        let p = policies([("com.example.notespad", 30)])
        // Last used at 0, slept, woke at 60 min. Idle clock restarts at wake.
        let r = evaluate([Fake.notes], p, context(at: 70 * minute, since: 60 * minute, grace: minute), last: [Fake.notes.id: start])
        #expect(r.due.isEmpty)
        #expect(r.nextCheck == start.addingTimeInterval(90 * minute))
        #expect(AutoQuitEvaluator.idleBaseline(for: Fake.notes, lastActive: start, sessionActiveSince: start.addingTimeInterval(60 * minute)) == start.addingTimeInterval(60 * minute))
    }

    @Test func declinedQuitIsNotRetried() {
        let p = policies([("com.example.notespad", 1)])
        let r = evaluate([Fake.notes], p, context(at: 3600), declined: [Fake.notes.id])
        #expect(r.due.isEmpty)
        #expect(r.nextCheck == nil, "no tight retry loop")
    }

    @Test func keepOpenWinsAndHideInsteadHides() {
        let keep = policies([("com.example.notespad", 1)], keepOpen: ["com.example.notespad": .keepRunning])
        #expect(evaluate([Fake.notes], keep, context(at: 3600)).due.isEmpty)

        let hide = policies([("com.example.notespad", 1)], keepOpen: ["com.example.notespad": .hideInstead])
        #expect(evaluate([Fake.notes], hide, context(at: 3600)).due.first?.action == .hide)

        var alreadyHidden = Fake.notes
        alreadyHidden.isHidden = true
        #expect(evaluate([alreadyHidden], hide, context(at: 3600)).due.isEmpty)
    }

    @Test func neverProducesForceQuit() {
        let p = policies([("com.example.notespad", 1), ("com.example.editor", 1)], keepOpen: ["com.example.editor": .hideInstead])
        let r = evaluate([Fake.notes, Fake.editor], p, context(at: 3600))
        #expect(r.due.count == 2)
        #expect(r.due.allSatisfy { $0.action != .forceQuit })
    }

    @Test func durationClampingAndLabels() {
        #expect(AutoQuitDuration.clamp(0) == 1)
        #expect(AutoQuitDuration.clamp(100_000) == 1440)
        #expect(AutoQuitDuration.label(minutes: 15) == "15 minutes")
        #expect(AutoQuitDuration.label(minutes: 60) == "1 hour")
        #expect(AutoQuitDuration.label(minutes: 240) == "4 hours")
        #expect(AutoQuitDuration.label(minutes: 90) == "1 hr 30 min")
        #expect(AutoQuitRule(bundleIdentifier: "x", displayName: "x", bundlePath: nil, idleMinutes: 0).idleMinutes == 1)
    }
}
