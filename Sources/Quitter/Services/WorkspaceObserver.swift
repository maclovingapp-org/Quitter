import AppKit

/// Subscribes to the public workspace and session notifications and forwards
/// them to the stores on the main actor. Purely event driven: no polling.
final class WorkspaceObserver {
    private let applications: ApplicationStore
    private let session: SessionStateService
    private var tokens: [any NSObjectProtocol] = []
    private var distributedTokens: [any NSObjectProtocol] = []
    private var inventoryObservation: NSKeyValueObservation?

    init(applications: ApplicationStore, session: SessionStateService) {
        self.applications = applications
        self.session = session
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter

        func observeApp(_ name: Notification.Name, _ handler: @escaping @MainActor (ApplicationStore, NSRunningApplication?) -> Void) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak applications] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    guard let applications else { return }
                    handler(applications, app)
                }
            }
            tokens.append(token)
        }

        observeApp(NSWorkspace.didLaunchApplicationNotification) { store, _ in store.scheduleRefresh() }
        observeApp(NSWorkspace.didTerminateApplicationNotification) { store, app in
            if let app { store.noteTerminated(app) } else { store.scheduleRefresh() }
        }
        observeApp(NSWorkspace.didActivateApplicationNotification) { store, app in
            if let app { store.noteActivated(app) } else { store.scheduleRefresh() }
        }
        observeApp(NSWorkspace.didDeactivateApplicationNotification) { store, app in
            if let app { store.noteDeactivated(app) } else { store.scheduleRefresh() }
        }
        observeApp(NSWorkspace.didHideApplicationNotification) { store, _ in store.scheduleRefresh() }
        observeApp(NSWorkspace.didUnhideApplicationNotification) { store, _ in store.scheduleRefresh() }

        func observeSession(_ name: Notification.Name, on center: NotificationCenter, into list: inout [any NSObjectProtocol], _ handler: @escaping @MainActor (SessionStateService) -> Void) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak session] _ in
                MainActor.assumeIsolated {
                    guard let session else { return }
                    handler(session)
                }
            }
            list.append(token)
        }

        observeSession(NSWorkspace.willSleepNotification, on: center, into: &tokens) { $0.systemWillSleep() }
        observeSession(NSWorkspace.didWakeNotification, on: center, into: &tokens) { $0.systemDidWake() }
        observeSession(NSWorkspace.screensDidSleepNotification, on: center, into: &tokens) { $0.screensDidSleep() }
        observeSession(NSWorkspace.screensDidWakeNotification, on: center, into: &tokens) { $0.screensDidWake() }
        observeSession(NSWorkspace.sessionDidResignActiveNotification, on: center, into: &tokens) { $0.sessionResigned() }
        observeSession(NSWorkspace.sessionDidBecomeActiveNotification, on: center, into: &tokens) { $0.sessionBecameActive() }

        // Screen lock is only published as a distributed notification.
        let distributed = DistributedNotificationCenter.default()
        observeSession(Notification.Name("com.apple.screenIsLocked"), on: distributed, into: &distributedTokens) { $0.screenLocked() }
        observeSession(Notification.Name("com.apple.screenIsUnlocked"), on: distributed, into: &distributedTokens) { $0.screenUnlocked() }

        // Catches UI-element and background apps, which do not always post launch notifications.
        inventoryObservation = NSWorkspace.shared.observe(\.runningApplications, options: []) { [weak applications] _, _ in
            Task { @MainActor in applications?.scheduleRefresh() }
        }
    }

    isolated deinit {
        let center = NSWorkspace.shared.notificationCenter
        tokens.forEach { center.removeObserver($0) }
        distributedTokens.forEach { DistributedNotificationCenter.default().removeObserver($0) }
    }
}
