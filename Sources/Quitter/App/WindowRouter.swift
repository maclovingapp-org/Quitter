import AppKit
import SwiftUI

/// Opens SwiftUI scenes from AppKit entry points (status item, global
/// shortcuts, Dock reopen) and makes sure they actually come forward.
///
/// SwiftUI only hands out `openWindow` / `openSettings` inside a view
/// hierarchy, so views capture them into this router as they appear. The
/// menu-bar panel's content is created at launch, so an action is always available.
@MainActor
final class WindowRouter {
    enum SceneID {
        static let controlRoom = "control-room"
        static let onboarding = "onboarding"
    }

    var openWindowAction: OpenWindowAction?
    var openSettingsAction: OpenSettingsAction?
    var dismissWindowAction: DismissWindowAction?
    private var primer: NSWindow?

    /// Captures SwiftUI's window actions at launch through a transparent,
    /// off-screen host, so shortcuts and the Dock can open windows before any
    /// Quitter view has been shown.
    func prime() {
        guard openWindowAction == nil else { return }
        let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 1, height: 1),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.transient, .ignoresCycle, .stationary]
        window.contentView = NSHostingView(rootView: Color.clear.frame(width: 1, height: 1).capturesWindowActions(self))
        window.orderBack(nil)
        primer = window
        Task { @MainActor in
            for _ in 0..<40 where self.openWindowAction == nil {
                try? await Task.sleep(for: .milliseconds(25))
            }
            self.primer?.orderOut(nil)
            self.primer = nil
        }
    }

    func openControlRoom() { open(SceneID.controlRoom) }

    func openOnboarding() { open(SceneID.onboarding) }

    func closeOnboarding() {
        if let dismissWindowAction {
            dismissWindowAction(id: SceneID.onboarding)
        } else {
            window(for: SceneID.onboarding)?.close()
        }
    }

    func openSettings() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if let openSettingsAction {
            openSettingsAction()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
        bringForward { $0.identifier?.rawValue.contains("Settings") == true || $0.title.contains("Settings") }
    }

    private func open(_ id: String) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if let existing = window(for: id), existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        guard let openWindowAction else {
            DiagnosticLog.error("Could not open \(id): no window action captured yet.")
            return
        }
        openWindowAction(id: id)
        bringForward { $0.identifier?.rawValue.hasPrefix(id) == true }
    }

    /// Brings a scene window SwiftUI is presenting on its own (such as first-run onboarding) to the front.
    func bringForwardWhenReady(_ id: String) {
        bringForward { $0.identifier?.rawValue.hasPrefix(id) == true }
    }

    func window(for id: String) -> NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(id) == true }
    }

    /// New scene windows appear on the next turn; order them front once they exist,
    /// so a window is never left hidden behind other apps.
    private func bringForward(matching predicate: @escaping (NSWindow) -> Bool) {
        Task { @MainActor in
            for _ in 0..<20 {
                if let window = NSApp.windows.first(where: { predicate($0) && $0.isVisible }) {
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                    return
                }
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
    }
}

/// Captures SwiftUI's window actions into the router.
struct WindowActionCapture: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismissWindow) private var dismissWindow
    let router: WindowRouter

    func body(content: Content) -> some View {
        content.onAppear {
            router.openWindowAction = openWindow
            router.openSettingsAction = openSettings
            router.dismissWindowAction = dismissWindow
        }
    }
}

extension View {
    func capturesWindowActions(_ router: WindowRouter) -> some View {
        modifier(WindowActionCapture(router: router))
    }
}
