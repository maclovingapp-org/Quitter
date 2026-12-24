import AppKit
import Observation
import QuitterCore

/// The live inventory of running applications and the shared multi-selection.
///
/// `NSWorkspace.shared.runningApplications` is the source of truth. Workspace
/// notifications and KVO trigger a coalesced refresh, so a burst of launches
/// produces one update a moment later instead of dozens of redraws.
@Observable
final class ApplicationStore {
    /// Every running process snapshot, including ones that are never listed.
    private(set) var apps: [RunningApplication] = []
    /// Shared by the menu-bar panel and the Control Room.
    var selection: Set<ApplicationIdentity> = [] {
        didSet { if selection != oldValue { onSelectionChange?(selection) } }
    }
    /// When each process was last seen frontmost (activated or deactivated).
    private(set) var lastActive: [ApplicationIdentity: Date] = [:]
    /// The most recent frontmost app other than Quitter. Opening Quitter's
    /// panel does not change which app counts as "Active".
    private(set) var frontmostPID: Int32?

    let classifier: ApplicationClassifier

    @ObservationIgnored private var handles: [ApplicationIdentity: NSRunningApplication] = [:]
    @ObservationIgnored private var refreshScheduled = false
    @ObservationIgnored var onTerminated: ((ApplicationIdentity) -> Void)?
    @ObservationIgnored var onInventoryChange: (() -> Void)?
    @ObservationIgnored var onSelectionChange: ((Set<ApplicationIdentity>) -> Void)?

    init() {
        classifier = ApplicationClassifier(
            selfBundleIdentifier: Bundle.main.bundleIdentifier,
            selfPID: ProcessInfo.processInfo.processIdentifier
        )
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier > 0, front.processIdentifier != classifier.selfPID {
            frontmostPID = front.processIdentifier
        }
        refresh()
    }

    // MARK: Derived lists

    /// Standard apps shown by default (includes protected apps such as Finder).
    var listedApps: [RunningApplication] {
        apps.filter { classifier.visibility(of: $0) == .standard }
    }

    var backgroundApps: [RunningApplication] {
        apps.filter { classifier.visibility(of: $0) == .background }
    }

    /// The "7 apps open" count: standard apps other than Quitter.
    var openCount: Int { listedApps.count }

    func app(for id: ApplicationIdentity) -> RunningApplication? {
        apps.first { $0.id == id }
    }

    func handle(for id: ApplicationIdentity) -> NSRunningApplication? {
        if let handle = handles[id] { return handle }
        // Fall back to the system in case the refresh has not caught up.
        // Without a launch date a reused PID can't be told apart, and this handle may be force quit.
        guard let launched = id.launchDate, let running = NSRunningApplication(processIdentifier: id.pid),
              running.launchDate == launched else { return nil }
        return running
    }

    var selectedApps: [RunningApplication] {
        apps.filter { selection.contains($0.id) && !$0.isTerminated }
    }

    // MARK: Refresh

    /// Coalesces bursts of notifications into one refresh on the next turn.
    func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard let self else { return }
            self.refreshScheduled = false
            self.refresh()
        }
    }

    func refresh() {
        let running = NSWorkspace.shared.runningApplications
        var nextHandles: [ApplicationIdentity: NSRunningApplication] = [:]
        var snapshots: [RunningApplication] = []
        snapshots.reserveCapacity(running.count)

        // Entries without a process (pid -1) cannot be quit, hidden, or activated.
        for app in running where !app.isTerminated && app.processIdentifier > 0 {
            let snapshot = Self.snapshot(of: app, frontmostPID: frontmostPID)
            nextHandles[snapshot.id] = app
            snapshots.append(snapshot)
        }

        let vanished = Set(handles.keys).subtracting(nextHandles.keys)
        handles = nextHandles
        if snapshots != apps { apps = snapshots }

        let liveIDs = Set(nextHandles.keys)
        if lastActive.keys.contains(where: { !liveIDs.contains($0) }) {
            lastActive = lastActive.filter { liveIDs.contains($0.key) }
        }
        let reconciled = SelectionReconciler.reconcile(selection, with: snapshots)
        if reconciled != selection { selection = reconciled }

        for id in vanished { onTerminated?(id) }
        onInventoryChange?()
    }

    static func snapshot(of app: NSRunningApplication, frontmostPID: Int32?) -> RunningApplication {
        let activation: ActivationKind = switch app.activationPolicy {
        case .regular: .regular
        case .accessory: .accessory
        case .prohibited: .prohibited
        @unknown default: .prohibited
        }
        let name = app.localizedName
            ?? app.bundleURL?.deletingPathExtension().lastPathComponent
            ?? app.executableURL?.lastPathComponent
            ?? ""
        return RunningApplication(
            id: ApplicationIdentity(pid: app.processIdentifier, launchDate: app.launchDate),
            bundleIdentifier: app.bundleIdentifier,
            name: name,
            bundleURL: app.bundleURL,
            activation: activation,
            isHidden: app.isHidden,
            isActive: app.processIdentifier == frontmostPID,
            isTerminated: app.isTerminated,
            launchDate: app.launchDate
        )
    }

    // MARK: Workspace events

    func noteActivated(_ app: NSRunningApplication) {
        let now = Date.now
        guard app.processIdentifier > 0, app.processIdentifier != classifier.selfPID else { return }
        if let previous = frontmostPID, let previousID = handles.keys.first(where: { $0.pid == previous }) {
            lastActive[previousID] = now
        }
        frontmostPID = app.processIdentifier
        lastActive[ApplicationIdentity(pid: app.processIdentifier, launchDate: app.launchDate)] = now
        scheduleRefresh()
    }

    func noteDeactivated(_ app: NSRunningApplication) {
        guard app.processIdentifier != classifier.selfPID else { return }
        lastActive[ApplicationIdentity(pid: app.processIdentifier, launchDate: app.launchDate)] = .now
        scheduleRefresh()
    }

    func noteTerminated(_ app: NSRunningApplication) {
        let id = ApplicationIdentity(pid: app.processIdentifier, launchDate: app.launchDate)
        if frontmostPID == app.processIdentifier { frontmostPID = nil }
        handles[id] = nil
        if let index = apps.firstIndex(where: { $0.id == id }) {
            apps.remove(at: index)
        }
        selection.remove(id)
        onTerminated?(id)
        scheduleRefresh()
    }

    // MARK: Selection helpers

    func toggleSelection(_ id: ApplicationIdentity) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    func selectAll(in visible: [RunningApplication]) {
        selection.formUnion(SelectionReconciler.selectAll(in: visible, classifier: classifier))
    }

    func clearSelection() { selection.removeAll() }
}
