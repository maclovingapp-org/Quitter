import MaclovingKit
import AppKit
import SwiftUI
import QuitterCore

/// The menu-bar item and its panel.
///
/// This is AppKit (`NSStatusItem` + `NSPopover`) rather than SwiftUI's
/// `MenuBarExtra` because Quitter needs things `MenuBarExtra` cannot do: open
/// the panel from a global shortcut, offer a right-click menu, support the
/// optional one-click quit behavior, and show an optional count. The panel's
/// content is entirely SwiftUI, and `NSPopover` gives it the system Liquid Glass.
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private let hosting: NSHostingController<AnyView>
    private var closedAt: Date = .distantPast

    init(model: AppModel) {
        self.model = model
        hosting = NSHostingController(rootView: AnyView(
            PanelView()
                .qaEnvironment()
                .environment(model)
                .capturesWindowActions(model.windows)
        ))
        hosting.sizingOptions = [.preferredContentSize]
        super.init()
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        // Load the panel content now so window actions are captured and the
        // first open is instant.
        _ = hosting.view
        updateAppearance()
    }

    var isPanelShown: Bool { popover.isShown }

    func updateAppearance() {
        let settings = model.settings.settings
        if settings.showMenuBarIcon {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.autosaveName = "Quitter"
                item.behavior = []
                if let button = item.button {
                    button.image = MenuBarSymbol.image()
                    button.imagePosition = .imageLeading
                    button.target = self
                    button.action = #selector(statusItemClicked(_:))
                    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
                    button.setAccessibilityLabel("Quitter")
                }
                statusItem = item
            }
        } else if let item = statusItem {
            if popover.isShown { popover.performClose(nil) }
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }

        guard let button = statusItem?.button else { return }
        let count = model.applications.openCount
        let title = settings.showMenuBarCount ? " \(count)" : ""
        if button.title != title {
            button.title = title
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .small), weight: .medium)
        }
        button.toolTip = count == 1 ? "Quitter — 1 app open" : "Quitter — \(count) apps open"
        button.setAccessibilityValue(count == 1 ? "1 app open" : "\(count) apps open")
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isSecondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if isSecondary {
            showMenu()
            return
        }
        if model.settings.settings.menuBarClickBehavior == .quitImmediately, !popover.isShown,
           event?.modifierFlags.contains(.option) != true {
            model.quitFromMenuBarClick()
            showPanel(activating: true)
            return
        }
        togglePanel()
    }

    /// QA: the same path as a left click on the menu-bar icon.
    func qaClick() {
        if model.settings.settings.menuBarClickBehavior == .quitImmediately, !popover.isShown {
            model.quitFromMenuBarClick()
            showPanel(activating: true)
        } else {
            togglePanel()
        }
    }

    func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
        } else if Date.now.timeIntervalSince(closedAt) > 0.2 {
            // Ignores the click that just dismissed a transient popover.
            showPanel(activating: true)
        }
    }

    func showPanel(activating: Bool) {
        guard !popover.isShown else {
            if activating { NSApp.activate(); popover.contentViewController?.view.window?.makeKey() }
            return
        }
        guard let button = statusItem?.button else {
            // No menu-bar icon: fall back to the Control Room.
            model.windows.openControlRoom()
            return
        }
        model.applications.refresh()
        model.panelPresentations += 1
        // Follow Quitter's Appearance setting rather than the menu bar's.
        popover.appearance = NSApp.appearance
        if activating { NSApp.activate() }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if activating { popover.contentViewController?.view.window?.makeKey() }
    }

    func closePanel() {
        if popover.isShown { popover.performClose(nil) }
    }

    /// True while the panel is the key window, so menu commands confirm there.
    var isPanelKey: Bool { popover.isShown && popover.contentViewController?.view.window?.isKeyWindow == true }

    func popoverDidClose(_ notification: Notification) {
        closedAt = .now
        model.panelSearch = ""
        if model.pendingConfirmation?.host == .panel { model.cancelPending() }
    }

    // MARK: Secondary menu

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(item("Open Quitter", #selector(menuOpenPanel)))
        menu.addItem(item("Open Control Room", #selector(menuOpenControlRoom)))
        menu.addItem(.separator())
        let quit = item("Quit Selected Apps", #selector(menuQuitSelected))
        quit.isEnabled = !model.actions.isBulkBusy && !model.applications.selectedApps.isEmpty
        menu.addItem(quit)
        let quitAll = item("Quit All Apps…", #selector(menuQuitAll))
        quitAll.isEnabled = !model.actions.isBulkBusy && model.quitAllCount > 0
        menu.addItem(quitAll)
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(menuSettings), key: ","))
        menu.addItem(item("Welcome Guide", #selector(menuOnboarding)))
        menu.addItem(item("About Quitter", #selector(menuAbout)))
        menu.addItem(item("Check for Updates…", #selector(menuCheckForUpdates)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Quitter", #selector(menuQuitApp), key: "q"))
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuOpenPanel() { showPanel(activating: true) }
    @objc private func menuOpenControlRoom() { model.windows.openControlRoom() }
    @objc private func menuQuitSelected() {
        model.request(.quit, targets: model.applications.selectedApps, trigger: .menuBarClick, host: .panel)
        showPanel(activating: true)
    }
    @objc private func menuQuitAll() {
        model.requestQuitAll(trigger: .menuBarClick, host: .panel)
        showPanel(activating: true)
    }
    @objc private func menuSettings() { model.windows.openSettings() }
    @objc private func menuOnboarding() { model.showOnboarding() }
    @objc private func menuAbout() { MaclovingAbout.show() }
    @objc private func menuCheckForUpdates() { model.macloving.updates.checkForUpdates() }
    @objc private func menuQuitApp() { NSApp.terminate(nil) }
}
