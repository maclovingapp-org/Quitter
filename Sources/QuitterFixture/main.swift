// Quitter Fixture: a harmless local app for exercising Quitter by hand.
//
// It holds no documents and does nothing except show one small window. It can be
// told to refuse normal quit requests (as an app with an unsaved-changes dialog
// would), so Quitter's Needs Attention and explicit Force Quit paths can be
// tested without touching real work.
//
//   open -n dist/QuitterFixture.app                       quits normally
//   open -n dist/QuitterFixture.app --args --refuse-quit  declines normal quit
import AppKit

final class FixtureDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var refuseQuit = CommandLine.arguments.contains("--refuse-quit")
    let toggle = NSButton(checkboxWithTitle: "Refuse normal quit requests", target: nil, action: nil)

    func applicationDidFinishLaunching(_ notification: Notification) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let title = NSTextField(labelWithString: "Quitter Fixture")
        title.font = .boldSystemFont(ofSize: 15)
        let detail = NSTextField(wrappingLabelWithString: "A harmless test app (pid \(pid)). It has no documents and is safe to quit or force quit.")
        detail.textColor = .secondaryLabelColor
        toggle.target = self
        toggle.action = #selector(toggleRefuse(_:))
        toggle.state = refuseQuit ? .on : .off

        let stack = NSStackView(views: [title, detail, toggle])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 140),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Quitter Fixture \(pid)"
        window.contentView = stack
        window.isReleasedWhenClosed = false
        // Cascade instances so several are distinguishable.
        let offset = CGFloat(pid % 8) * 28
        window.setFrameTopLeftPoint(NSPoint(x: 120 + offset, y: (NSScreen.main?.visibleFrame.maxY ?? 800) - 80 - offset))
        window.orderFrontRegardless()
        self.window = window

        let menu = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: "Quit Quitter Fixture", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(appItem)
        NSApp.mainMenu = menu
    }

    @objc func toggleRefuse(_ sender: NSButton) {
        refuseQuit = sender.state == .on
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        refuseQuit ? .terminateCancel : .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

let app = NSApplication.shared
let delegate = FixtureDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
