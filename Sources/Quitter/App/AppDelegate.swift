import AppKit

/// Used only for what SwiftUI cannot express: the activation policy of a
/// menu-bar-first app, the status item, and Dock reopen behavior.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel.shared
    private var windowTokens: [any NSObjectProtocol] = []
    private var qa: QAChannel?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A menu-bar utility has no windows most of the time; macOS must not
        // treat that as idle and terminate it automatically.
        ProcessInfo.processInfo.automaticTerminationSupportEnabled = false
        ProcessInfo.processInfo.disableAutomaticTermination("Quitter stays in the menu bar")
        ProcessInfo.processInfo.disableSuddenTermination()

        // Menu-bar utility by default; a Dock icon appears while a window is open.
        NSApp.setActivationPolicy(model.settings.settings.showDockIcon || model.settings.settings.needsOnboarding ? .regular : .accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        // SwiftUI re-enables automatic termination while it restores scenes;
        // take the assertion again once launch has settled.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            ProcessInfo.processInfo.disableAutomaticTermination("Quitter stays in the menu bar")
        }
        model.windows.prime()
        model.statusItem = StatusItemController(model: model)
        qa = QAChannel(model: model)
        qa?.start()

        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification] {
            windowTokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Let the window finish closing before deciding.
                Task { @MainActor in self?.model.updateActivationPolicy() }
            })
        }

        // First launch: the onboarding scene is presented by SwiftUI; make sure it comes forward.
        if model.settings.settings.needsOnboarding {
            NSApp.activate()
            model.windows.bringForwardWhenReady(WindowRouter.SceneID.onboarding)
        }
    }

    /// Opening Quitter again (Finder, Spotlight, Dock) shows the Control Room.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            model.windows.openControlRoom()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.settings.flush()
        model.policies.flush()
        model.activity.flush()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
