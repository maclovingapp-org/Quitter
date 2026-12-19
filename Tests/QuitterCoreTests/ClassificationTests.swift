import Foundation
import Testing
@testable import QuitterCore

@Suite("Classification")
struct ClassificationTests {
    let c = Fake.classifier

    @Test func regularAppsAreStandard() {
        #expect(c.visibility(of: Fake.notes) == .standard)
        #expect(c.visibility(of: Fake.browser) == .standard, "hidden apps stay listed")
        #expect(c.protection(of: Fake.notes) == nil)
    }

    @Test func finderIsListedButProtected() {
        #expect(c.visibility(of: Fake.finder) == .standard)
        #expect(c.protection(of: Fake.finder) == .system)
        #expect(!c.canQuit(Fake.finder))
        #expect(c.canHide(Fake.finder))
    }

    @Test func quitterIsExcludedAndProtected() {
        #expect(c.visibility(of: Fake.quitter) == .excluded)
        #expect(c.protection(of: Fake.quitter) == .quitter)
        #expect(c.isSelf(Fake.quitter))
        // Matched by PID even without a bundle identifier.
        var anon = Fake.quitter
        anon.bundleIdentifier = nil
        #expect(c.isSelf(anon))
    }

    @Test func thirdPartyMenuBarAppsAreBackground() {
        #expect(c.visibility(of: Fake.menuUtility) == .background)
        #expect(c.canQuit(Fake.menuUtility))
        #expect(!c.canHide(Fake.menuUtility))
    }

    @Test func systemAgentsHelpersAndDaemonsAreNeverShown() {
        #expect(c.visibility(of: Fake.appleAgent) == .excluded)
        #expect(c.visibility(of: Fake.nestedHelper) == .excluded)
        #expect(c.visibility(of: Fake.daemon) == .excluded)
        #expect(c.visibility(of: Fake.dock) == .excluded)
        #expect(c.protection(of: Fake.dock) == .system)
    }

    @Test func accessoryWithoutBundleIsExcluded() {
        var odd = Fake.menuUtility
        odd.bundleURL = nil
        #expect(c.visibility(of: odd) == .excluded)
    }

    @Test func protectedByNameWhenBundleIDMissing() {
        var loginwindow = Fake.app("loginwindow", pid: 55, activation: .regular)
        loginwindow.bundleIdentifier = nil
        #expect(c.protection(of: loginwindow) == .system)
    }

    @Test func listQueryFiltersAndSearches() {
        let apps = [Fake.notes, Fake.editor, Fake.browser, Fake.finder, Fake.quitter, Fake.menuUtility, Fake.appleAgent, Fake.daemon]
        let policies = PolicySet(keepOpen: ["com.example.editor": KeepOpenRule(bundleIdentifier: "com.example.editor", displayName: "Editor", bundlePath: nil)])

        let all = AppListQuery(filter: .all).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(all == ["Browser", "Editor", "Finder", "Notes Pad"])

        let hidden = AppListQuery(filter: .hidden).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(hidden == ["Browser"])

        let visible = AppListQuery(filter: .visible).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(visible == ["Editor", "Finder", "Notes Pad"])

        let kept = AppListQuery(filter: .keptOpen).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(kept == ["Editor"])

        let background = AppListQuery(filter: .background).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(background == ["Menu Utility"])

        let search = AppListQuery(searchText: "  nOTE ", filter: .all).apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(search == ["Notes Pad"])

        let byBundle = AppListQuery(searchText: "apple.finder").apply(to: apps, classifier: c, policies: policies).map(\.name)
        #expect(byBundle == ["Finder"])
    }

    @Test func recentActivitySortPutsActiveFirst() {
        var active = Fake.editor
        active.isActive = true
        let last: [ApplicationIdentity: Date] = [Fake.notes.id: Fake.epoch.addingTimeInterval(100), Fake.browser.id: Fake.epoch.addingTimeInterval(50)]
        let sorted = AppListQuery(sort: .recentActivity).apply(to: [Fake.notes, active, Fake.browser], classifier: c, policies: PolicySet(), lastActivation: last)
        #expect(sorted.map(\.name) == ["Editor", "Notes Pad", "Browser"])
    }

    @Test func rowStatusPriority() {
        let policies = PolicySet(keepOpen: ["com.example.editor": KeepOpenRule(bundleIdentifier: "com.example.editor", displayName: "Editor", bundlePath: nil)])
        func s(_ a: RunningApplication, pending: Bool = false, attention: Bool = false) -> RowStatus? {
            RowStatusResolver.status(for: a, pending: pending, needsAttention: attention, classifier: c, policies: policies)
        }
        #expect(s(Fake.notes) == nil)
        #expect(s(Fake.browser) == .hidden)
        #expect(s(Fake.editor) == .keptOpen)
        #expect(s(Fake.finder) == .protected)
        #expect(s(Fake.notes, pending: true) == .quitting)
        #expect(s(Fake.notes, pending: true, attention: true) == .needsAttention)
    }
}
