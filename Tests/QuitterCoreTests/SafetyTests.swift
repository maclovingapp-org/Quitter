import Foundation
import Testing
@testable import QuitterCore

@Suite("Safety")
struct SafetyTests {
    private func decode(_ json: String) throws -> PolicySet {
        try JSONFileStore<PolicySet>.makeDecoder().decode(PolicySet.self, from: Data(json.utf8))
    }

    @Test func oneBadRuleDoesNotDropTheOthers() throws {
        let set = try decode("""
        {"keepOpen":{
          "a.good":{"bundleIdentifier":"a.good","displayName":"Good","behavior":"hideInstead","dateAdded":"2026-01-01T00:00:00Z"},
          "b.newer":{"bundleIdentifier":"b.newer","displayName":"Newer","behavior":"somethingNew","dateAdded":"2026-01-01T00:00:00Z"},
          "c.broken":{"displayName":7}},
         "autoQuit":{
          "d.good":{"bundleIdentifier":"d.good","displayName":"D","idleMinutes":30,"isEnabled":true,"dateAdded":"2026-01-01T00:00:00Z"},
          "e.broken":{"bundleIdentifier":"e.broken","idleMinutes":"soon"}}}
        """)
        #expect(set.keepOpen["a.good"]?.behavior == .hideInstead)
        #expect(set.keepOpen["b.newer"]?.behavior == .keepRunning) // the safest reading
        #expect(set.keepOpen["c.broken"] == nil)
        #expect(set.autoQuit.keys.sorted() == ["d.good"])
    }

    @Test func rulesSurviveARoundTrip() throws {
        var set = PolicySet()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        set.keepOpen["x"] = KeepOpenRule(bundleIdentifier: "x", displayName: "X", bundlePath: nil, behavior: .hideInstead, dateAdded: date)
        set.autoQuit["y"] = AutoQuitRule(bundleIdentifier: "y", displayName: "Y", bundlePath: "/Applications/Y.app", dateAdded: date)
        let data = try JSONFileStore<PolicySet>.makeEncoder().encode(set)
        #expect(try JSONFileStore<PolicySet>.makeDecoder().decode(PolicySet.self, from: data) == set)
    }

    @Test(arguments: [0, -5, Int.min, Int.max]) func badIdleTimesInTheFileAreClamped(_ minutes: Int) throws {
        let set = try decode("""
        {"autoQuit":{"d":{"bundleIdentifier":"d","displayName":"D","idleMinutes":\(minutes),"isEnabled":true,"dateAdded":"2026-01-01T00:00:00Z"}}}
        """)
        let interval = try #require(set.autoQuit["d"]).idleInterval
        #expect((60...86_400).contains(interval))
    }

    @Test func autoQuitLeavesAnAppTheUserReturnedTo() {
        let id = Fake.notes.id, decided = Fake.epoch
        func idle(_ last: Date?, front: Int32?) -> Bool {
            AutoQuitEvaluator.isStillIdle(id, decidedAt: decided, lastActive: last, frontmostPID: front)
        }
        #expect(idle(nil, front: nil))
        #expect(idle(decided.addingTimeInterval(-600), front: 1))
        #expect(!idle(decided.addingTimeInterval(-600), front: id.pid))
        #expect(!idle(decided.addingTimeInterval(1), front: 1)) // used and left again
    }

    @Test func thousandsOfAppsAndRules() {
        var policies = PolicySet()
        let apps = (0..<5_000).map { i -> RunningApplication in
            let id = "com.example.app\(i)"
            if i % 3 == 0 { policies.keepOpen[id] = KeepOpenRule(bundleIdentifier: id, displayName: id, bundlePath: nil) }
            policies.autoQuit[id] = AutoQuitRule(bundleIdentifier: id, displayName: id, bundlePath: nil, idleMinutes: 1)
            return Fake.app("App \(i)", pid: Int32(1_000 + i), bundleID: id)
        } + [Fake.finder, Fake.dock, Fake.quitter]
        let planner = ActionPlanner(classifier: Fake.classifier, policies: policies)
        let elapsed = ContinuousClock().measure {
            let plan = try? planner.plan(.quit, targets: apps + apps, trigger: .popover, scope: .bulk)
            #expect(plan?.quit.contains { $0.bundleIdentifier == "com.apple.finder" || $0.pid == Fake.selfPID } == false)
            #expect(plan?.quit.count == 5_000 - 1_667)
            let context = AutoQuitContext(now: Fake.epoch.addingTimeInterval(3600), masterEnabled: true, isSessionActive: true,
                                          sessionActiveSince: Fake.epoch, graceInterval: 0, frontmostPID: 1_001)
            let result = AutoQuitEvaluator.evaluate(apps: apps, policies: policies, lastActive: [:], declined: [], inFlight: [],
                                                    context: context, classifier: Fake.classifier)
            #expect(result.due.count == 5_000 - 1_667 - 1)
        }
        print("STRESS 5,000 apps: \(elapsed)")
        #expect(elapsed < .seconds(3))
    }
}
