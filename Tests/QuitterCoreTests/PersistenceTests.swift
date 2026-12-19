import Foundation
import Testing
@testable import QuitterCore

@Suite("Persistence")
struct PersistenceTests {
    func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("QuitterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func settingsRoundTrip() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = JSONFileStore(url: dir.appendingPathComponent("settings.json")) { AppSettings() }

        var s = AppSettings()
        s.hasCompletedOnboarding = true
        s.menuBarClickBehavior = .quitImmediately
        s.appearance = .dark
        s.autoQuitEnabled = true
        s.autoQuitGraceMinutes = 2
        s.shortcuts[.hideSelected] = KeyShortcut(keyCode: 4, modifiers: [.control, .option], keyLabel: "H")
        s.shortcuts[.showQuitter] = nil
        s.runningFilter = .background
        try store.save(s)

        let loaded = store.load()
        #expect(!loaded.recoveredFromCorruption)
        #expect(loaded.value == s)
        #expect(loaded.value.shortcuts[.showQuitter] == nil, "a cleared default stays cleared")
    }

    @Test func policiesAndActivityRoundTrip() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let policyStore = JSONFileStore(url: dir.appendingPathComponent("policies.json")) { PolicySet() }
        var p = PolicySet()
        p.keepOpen["com.example.a"] = KeepOpenRule(bundleIdentifier: "com.example.a", displayName: "A", bundlePath: "/Applications/A.app", behavior: .hideInstead, dateAdded: Fake.epoch)
        p.autoQuit["com.example.b"] = AutoQuitRule(bundleIdentifier: "com.example.b", displayName: "B", bundlePath: nil, idleMinutes: 45, dateAdded: Fake.epoch)
        try policyStore.save(p)
        #expect(policyStore.load().value == p)

        let activityStore = JSONFileStore(url: dir.appendingPathComponent("activity.json")) { ActivityLog() }
        var log = ActivityLog()
        log.record(ActivitySession(date: Fake.epoch, trigger: .shortcut, action: .quit, entries: [
            ActivityEntry(name: "A", bundleIdentifier: "com.example.a", outcome: .quit),
        ]))
        try activityStore.save(log)
        #expect(activityStore.load().value == log)
    }

    @Test func missingFileGivesDefaults() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let result = JSONFileStore(url: dir.appendingPathComponent("nope.json")) { AppSettings() }.load()
        #expect(result.value == AppSettings())
        #expect(!result.recoveredFromCorruption)
    }

    @Test func corruptFileIsQuarantinedAndDefaultsReturned() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("settings.json")
        try Data("{ this is not json".utf8).write(to: url)

        let store = JSONFileStore(url: url) { AppSettings() }
        let result = store.load()
        #expect(result.recoveredFromCorruption)
        #expect(result.value == AppSettings())
        let quarantined = try #require(result.quarantinedTo)
        #expect(FileManager.default.fileExists(atPath: quarantined.path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try String(contentsOf: quarantined, encoding: .utf8).contains("not json"))

        // The next save works normally.
        try store.save(AppSettings())
        #expect(!store.load().recoveredFromCorruption)
    }

    @Test func partiallyInvalidSettingsKeepGoodValues() throws {
        let json = """
        {"hasCompletedOnboarding": true, "appearance": "neon", "autoQuitGraceMinutes": -4,
         "showMenuBarIcon": false, "showDockIcon": false, "futureField": 12}
        """
        let s = try JSONFileStore<AppSettings>.makeDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(s.hasCompletedOnboarding)
        #expect(s.appearance == .system, "unknown enum falls back")
        #expect(s.autoQuitGraceMinutes == 1, "clamped")
        #expect(s.showDockIcon, "never both icons hidden")
        #expect(s.shortcuts[.showQuitter] == .defaultShowQuitter)
    }

    @Test func onboardingIsShownAgainWhenTheGuideGrows() throws {
        var s = AppSettings()
        #expect(s.needsOnboarding)
        s.markOnboardingComplete()
        #expect(!s.needsOnboarding)
        // A settings file from before the Permissions page existed.
        let old = try JSONFileStore<AppSettings>.makeDecoder().decode(AppSettings.self, from: Data(#"{"hasCompletedOnboarding": true}"#.utf8))
        #expect(old.needsOnboarding)
    }

    @Test func activityLogIsRollingAndNewestFirst() {
        var log = ActivityLog(limit: 3)
        for i in 0..<5 {
            log.record(ActivitySession(date: Fake.epoch.addingTimeInterval(Double(i)), trigger: .popover, action: .quit, entries: []))
        }
        #expect(log.sessions.count == 3)
        #expect(log.sessions.first?.date == Fake.epoch.addingTimeInterval(4))
        log.removeAll()
        #expect(log.sessions.isEmpty)
    }
}
