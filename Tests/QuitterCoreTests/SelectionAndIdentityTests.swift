import Foundation
import Testing
@testable import QuitterCore

@Suite("Identity and selection")
struct SelectionAndIdentityTests {
    @Test func identityIsPIDPlusLaunchDate() {
        let a = ApplicationIdentity(pid: 10, launchDate: Fake.epoch)
        let same = ApplicationIdentity(pid: 10, launchDate: Fake.epoch)
        let reusedPID = ApplicationIdentity(pid: 10, launchDate: Fake.epoch.addingTimeInterval(5))
        #expect(a == same)
        #expect(a.hashValue == same.hashValue)
        #expect(a != reusedPID)
    }

    @Test func identitySurvivesSnapshotChanges() {
        var snapshot = Fake.notes
        let before = snapshot.id
        snapshot.isHidden = true
        snapshot.isActive = true
        snapshot.name = "Renamed"
        #expect(snapshot.id == before)
    }

    @Test func selectionDropsQuitAppsAndIgnoresRelaunches() {
        let selection: Set = [Fake.notes.id, Fake.editor.id]
        // Editor quits and relaunches with a new PID.
        let relaunched = Fake.app("Editor", pid: 202, launched: Fake.epoch.addingTimeInterval(60))
        let reconciled = SelectionReconciler.reconcile(selection, with: [Fake.notes, relaunched, Fake.browser])
        #expect(reconciled == [Fake.notes.id])
    }

    @Test func selectionKeepsAppsThatChangeState() {
        var hidden = Fake.notes
        hidden.isHidden = true
        let reconciled = SelectionReconciler.reconcile([Fake.notes.id], with: [hidden])
        #expect(reconciled == [Fake.notes.id])
    }

    @Test func terminatedSnapshotsAreDropped() {
        var gone = Fake.notes
        gone.isTerminated = true
        #expect(SelectionReconciler.reconcile([Fake.notes.id], with: [gone]).isEmpty)
    }

    @Test func selectAllIsConservative() {
        let visible = [Fake.notes, Fake.finder, Fake.menuUtility, Fake.browser]
        let all = SelectionReconciler.selectAll(in: visible, classifier: Fake.classifier)
        #expect(all == [Fake.notes.id, Fake.browser.id])
    }

    @Test func restoreByBundleIdentifier() {
        let persisted = SelectionReconciler.persistable([Fake.notes.id, Fake.browser.id], in: [Fake.notes, Fake.browser, Fake.editor])
        #expect(persisted == ["com.example.browser", "com.example.notespad"])
        let relaunchedNotes = Fake.app("Notes Pad", pid: 500)
        let restored = SelectionReconciler.restore(bundleIdentifiers: persisted + ["com.apple.finder"], in: [relaunchedNotes, Fake.editor, Fake.finder], classifier: Fake.classifier)
        #expect(restored == [relaunchedNotes.id])
    }

    @Test func displayNameFallsBack() {
        var a = Fake.notes
        a.name = "  "
        #expect(a.displayName == "com.example.notespad")
        a.bundleIdentifier = nil
        #expect(a.displayName == "Process 101")
    }
}
