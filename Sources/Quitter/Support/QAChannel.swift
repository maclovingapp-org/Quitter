import AppKit
import Carbon.HIToolbox
import SwiftUI
import QuitterCore

/// A development-only control channel for exercising the real app from
/// `script/qa.sh`. It exists only when Quitter is launched with
/// `QUITTER_QA=1`; normal launches never listen.
///
/// Safety interlock: while QA mode is on, Quitter refuses to quit, hide,
/// force quit, or activate any app except the bundled Quitter Fixture, so a
/// test can never touch real work.
@MainActor
enum QAMode {
    static let isEnabled = ProcessInfo.processInfo.environment["QUITTER_QA"] == "1"
    static let fixtureBundleID = "com.macloving.quitter.fixture"

    /// Simulated accessibility settings for visual verification of fallbacks.
    static var reduceTransparency: Bool { ProcessInfo.processInfo.environment["QUITTER_QA_REDUCE_TRANSPARENCY"] == "1" }
    static var reduceMotion: Bool { ProcessInfo.processInfo.environment["QUITTER_QA_REDUCE_MOTION"] == "1" }
    static var increaseContrast: Bool { ProcessInfo.processInfo.environment["QUITTER_QA_INCREASE_CONTRAST"] == "1" }
}

/// Applies QA accessibility simulations. A no-op outside QA mode.
struct QAEnvironment: ViewModifier {
    func body(content: Content) -> some View {
        if QAMode.isEnabled {
            content
                .transformEnvironment(\.self) { env in
                    if QAMode.reduceTransparency { env._accessibilityReduceTransparency = true }
                    if QAMode.reduceMotion { env._accessibilityReduceMotion = true }
                    if QAMode.increaseContrast { env._colorSchemeContrast = .increased }
                }
        } else {
            content
        }
    }
}

extension View {
    func qaEnvironment() -> some View { modifier(QAEnvironment()) }
}

@MainActor
final class QAChannel {
    private let model: AppModel
    private var token: (any NSObjectProtocol)?

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        guard QAMode.isEnabled else { return }
        model.actions.qaAllowList = [QAMode.fixtureBundleID]
        token = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.macloving.quitter.qa"), object: nil, queue: .main
        ) { [weak self] note in
            let command = note.object as? String ?? ""
            MainActor.assumeIsolated { self?.run(command) }
        }
        DiagnosticLog.info("QA mode on: actions limited to \(QAMode.fixtureBundleID).")
    }

    private func apps(_ bundleID: String) -> [RunningApplication] {
        model.applications.apps.filter { $0.bundleIdentifier == bundleID }
    }

    private func run(_ line: String) {
        var parts = line.split(separator: " ").map(String.init)
        guard !parts.isEmpty else { return }
        let command = parts.removeFirst()
        let arg = parts.first ?? ""
        DiagnosticLog.info("QA: \(line)")
        switch command {
        case "panel": model.statusItem?.showPanel(activating: true)
        case "panel-close": model.statusItem?.closePanel()
        case "status-click": model.statusItem?.qaClick()
        case "control-room": model.windows.openControlRoom()
        case "settings": model.windows.openSettings()
        case "onboarding": model.showOnboarding()
        case "onboarding-next": model.onboarding.next()
        case "onboarding-back": model.onboarding.back()
        case "onboarding-finish":
            model.completeOnboarding()
            model.statusItem?.showPanel(activating: true)
        case "close-windows":
            NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.forEach { $0.performClose(nil) }
        case "destination":
            if let d = ControlRoomDestination(rawValue: arg) { model.destination = d }
        case "settings-tab":
            if let tab = SettingsTab(rawValue: arg) { model.settingsTab = tab }
        case "select":
            for app in apps(arg) { model.applications.selection.insert(app.id) }
        case "select-all": model.applications.selectAll(in: model.applications.listedApps)
        case "clear": model.applications.clearSelection()
        case "search": model.panelSearch = parts.joined(separator: " ")
        case "background": model.panelShowsBackground = arg == "on"
        case "quit-selected": model.request(.quit, targets: model.applications.selectedApps, trigger: .popover, host: .panel)
        case "hide-selected": model.request(.hide, targets: model.applications.selectedApps, trigger: .popover, host: .panel)
        case "force-quit-selected": model.request(.forceQuit, targets: model.applications.selectedApps, trigger: .popover, host: arg == "room" ? .controlRoom : .panel)
        case "quit-all-request": model.requestQuitAll(force: arg == "force", trigger: .popover, host: .panel)
        case "confirm": model.confirmPending()
        case "cancel": model.cancelPending()
        case "done": model.actions.dismissResult()
        case "quit": apps(arg).forEach { model.actions.quit($0, trigger: .popover) }
        case "force-quit": apps(arg).forEach { model.requestForceQuit($0, trigger: .popover, host: .panel) }
        case "hide": apps(arg).forEach { model.actions.hide($0, trigger: .popover) }
        case "unhide": apps(arg).forEach { model.actions.unhide($0) }
        case "activate": apps(arg).first.map { model.actions.activate($0) }
        case "keep-open":
            let mode = parts.dropFirst().first ?? "keep"
            if let app = apps(arg).first, let ref = AppReference(app) {
                switch mode {
                case "hide": model.policies.setKeepOpen(ref, behavior: .hideInstead)
                case "off": model.policies.removeKeepOpen(ref.bundleIdentifier)
                default: model.policies.setKeepOpen(ref, behavior: .keepRunning)
                }
            }
        case "auto-quit":
            let value = parts.dropFirst().first ?? "off"
            if let app = apps(arg).first, let ref = AppReference(app) {
                if let minutes = Int(value) {
                    model.policies.addAutoQuit(ref, minutes: minutes)
                    model.policies.updateAutoQuit(ref.bundleIdentifier) { $0.idleMinutes = minutes; $0.isEnabled = true }
                } else {
                    model.policies.removeAutoQuit(ref.bundleIdentifier)
                }
            }
        case "auto-quit-master": model.settings.settings.autoQuitEnabled = arg == "on"
        case "grace": model.settings.settings.autoQuitGraceMinutes = Int(arg) ?? 5
        case "evaluate": model.autoQuit.evaluate()
        case "appearance": model.settings.settings.appearance = AppearancePreference(rawValue: arg) ?? .system
        case "click-behavior": model.settings.settings.menuBarClickBehavior = arg == "quit" ? .quitImmediately : .openPanel
        case "count": model.settings.settings.showMenuBarCount = arg == "on"
        case "dock": model.settings.settings.showDockIcon = arg == "on"
        case "reduce-motion": model.settings.settings.reduceMotion = arg == "on"
        case "restore-selection": model.settings.settings.restoreLastSelection = arg == "on"
        case "confirm-single": model.settings.settings.confirmSingleForceQuit = arg == "on"
        case "launch-at-login": model.launchAtLogin.setEnabled(arg == "on")
        case "shortcut":
            // shortcut <action> <keyCode> <mods: c o s m letters> <label>
            if let action = ShortcutAction(rawValue: arg), parts.count >= 4, let code = UInt16(parts[1]) {
                var mods: ShortcutModifiers = []
                if parts[2].contains("c") { mods.insert(.control) }
                if parts[2].contains("o") { mods.insert(.option) }
                if parts[2].contains("s") { mods.insert(.shift) }
                if parts[2].contains("m") { mods.insert(.command) }
                let candidate = KeyShortcut(keyCode: code, modifiers: mods, keyLabel: parts[3])
                let result = ShortcutValidator.validate(candidate, for: action, assigned: model.settings.settings.shortcuts,
                                                        systemReserved: GlobalShortcutService.systemReservedShortcuts())
                DiagnosticLog.info("QA shortcut validation for \(candidate): \(result)")
                if result.isAcceptable { model.settings.setShortcut(candidate, for: action) }
            } else if let action = ShortcutAction(rawValue: arg), parts.count == 2, parts[1] == "none" {
                model.settings.setShortcut(nil, for: action)
            }
        case "hotkey":
            // Delivers a real Carbon hot-key event through the installed handler.
            if let action = ShortcutAction(rawValue: arg), let index = ShortcutAction.allCases.firstIndex(of: action) {
                model.shortcuts.qaDeliver(index: index)
            }
        case "key": postKey(parts)
        case "option": postFlags(arg == "on" ? .option : [])
        case "window-size":
            if let window = model.windows.window(for: WindowRouter.SceneID.controlRoom), parts.count >= 2,
               let w = Double(parts[0]), let h = Double(parts[1]) {
                var frame = window.frame
                frame.origin.y += frame.height - h
                frame.size = NSSize(width: w, height: h)
                window.setFrame(frame, display: true, animate: false)
            }
        case "dump": dump(to: arg)
        case "ax": dumpAccessibility(to: arg)
        default:
            DiagnosticLog.error("QA: unknown command \(command)")
        }
    }

    // MARK: Synthetic input (in-process only)

    private func postKey(_ parts: [String]) {
        guard let name = parts.first else { return }
        let mods = parts.dropFirst().first ?? ""
        var flags: NSEvent.ModifierFlags = []
        if mods.contains("m") { flags.insert(.command) }
        if mods.contains("o") { flags.insert(.option) }
        if mods.contains("s") { flags.insert(.shift) }
        if mods.contains("c") { flags.insert(.control) }
        let table: [String: (UInt16, String)] = [
            "down": (125, String(UnicodeScalar(NSDownArrowFunctionKey)!)),
            "up": (126, String(UnicodeScalar(NSUpArrowFunctionKey)!)),
            "space": (49, " "), "return": (36, "\r"), "escape": (53, "\u{1b}"), "tab": (48, "\t"),
            "delete": (51, "\u{7f}"),
        ]
        let (code, chars): (UInt16, String) = table[name] ?? (UInt16(kVK_ANSI_A), name)
        let window = NSApp.keyWindow
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: window?.windowNumber ?? 0, context: nil, characters: chars,
                                            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) {
                NSApp.postEvent(event, atStart: false)
            }
        }
    }

    private func postFlags(_ flags: NSEvent.ModifierFlags) {
        let window = NSApp.keyWindow
        if let event = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: window?.windowNumber ?? 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                                        isARepeat: false, keyCode: flags.contains(.option) ? 58 : 58) {
            NSApp.postEvent(event, atStart: false)
        }
    }

    // MARK: State dumps

    private func dump(to path: String) {
        let apps = model.applications.listedApps.map { app -> [String: Any] in
            [
                "name": app.displayName, "bundleID": app.bundleIdentifier ?? "", "pid": app.pid,
                "hidden": app.isHidden, "active": app.isActive,
                "selected": model.applications.selection.contains(app.id),
                "status": model.status(for: app)?.title ?? "",
            ]
        }
        var run: [String: Any] = [:]
        if let bulk = model.actions.bulkRun {
            run = ["phase": "\(bulk.phase)", "phrases": bulk.summary.phrases, "headline": bulk.summary.headline,
                   "items": bulk.items.map { "\($0.app.displayName): \($0.state)" }]
        }
        let s = model.settings.settings
        let state: [String: Any] = [
            "openCount": model.applications.openCount,
            "apps": apps.filter { ($0["bundleID"] as? String) == QAMode.fixtureBundleID || ($0["selected"] as? Bool) == true },
            "selectionCount": model.applications.selection.count,
            "panelShown": model.statusItem?.isPanelShown ?? false,
            "panelSearch": model.panelSearch,
            "pendingConfirmation": model.pendingConfirmation?.title ?? "",
            "bulkRun": run,
            "attention": model.actions.attention.map { "\($0.key.pid): \($0.value)" },
            "pending": model.actions.pending.map { $0.pid },
            "autoQuit": [
                "enabled": s.autoQuitEnabled, "status": model.autoQuit.statusLine ?? "",
                "deadlines": model.autoQuit.evaluation.deadlines.map { "\($0.key.pid): \($0.value.formatted(.iso8601))" },
                "declined": model.autoQuit.declined.keys.map(\.pid),
                "nextCheck": model.autoQuit.evaluation.nextCheck?.formatted(.iso8601) ?? "",
            ],
            "keepOpen": model.policies.keepOpenRules.map { "\($0.bundleIdentifier)=\($0.behavior.rawValue)" },
            "autoQuitRules": model.policies.autoQuitRules.map { "\($0.bundleIdentifier)=\($0.idleMinutes)m enabled:\($0.isEnabled)" },
            "shortcuts": s.shortcuts.map { "\($0.key.rawValue)=\($0.value)" },
            "shortcutErrors": model.shortcuts.registrationErrors.map { "\($0.key.rawValue): \($0.value)" },
            "launchAtLogin": model.launchAtLogin.state.title,
            "launchAtLoginError": model.launchAtLogin.lastError ?? "",
            "settings": ["onboarded": !s.needsOnboarding, "appearance": s.appearance.rawValue,
                         "clickBehavior": s.menuBarClickBehavior.rawValue, "count": s.showMenuBarCount,
                         "dock": s.showDockIcon, "restoreSelection": s.restoreLastSelection,
                         "destination": s.controlRoomDestination.rawValue],
            "activationPolicy": NSApp.activationPolicy() == .regular ? "regular" : "accessory",
            "isActive": NSApp.isActive,
            "windows": NSApp.windows.filter(\.isVisible).map { "\($0.identifier?.rawValue ?? "-") '\($0.title)' key:\($0.isKeyWindow) \(Int($0.frame.width))x\(Int($0.frame.height))" },
            "activity": model.activity.sessions.prefix(6).map { "\($0.trigger.rawValue) \($0.action.rawValue): \($0.summary.phrases.joined(separator: ", "))" },
            "keyWindowFirstResponder": String(describing: NSApp.keyWindow?.firstResponder.map { type(of: $0) }),
        ]
        if let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }

    /// Writes the accessibility tree Quitter exposes (what VoiceOver reads) for its visible windows.
    private func dumpAccessibility(to path: String) {
        var lines: [String] = []
        func attribute(_ object: NSObject, _ name: String) -> Any? {
            guard object.responds(to: Selector(name)) else { return nil }
            return object.value(forKey: name)
        }
        func walk(_ element: Any, depth: Int) {
            guard depth < 40, let node = element as? NSObject else { return }
            let role = (attribute(node, "accessibilityRole") as? String) ?? "?"
            let label = (attribute(node, "accessibilityLabel") as? String).flatMap { $0.isEmpty ? nil : $0 }
            let title = (attribute(node, "accessibilityTitle") as? String).flatMap { $0.isEmpty ? nil : $0 }
            let value = attribute(node, "accessibilityValue").map { String(describing: $0) }
            let help = (attribute(node, "accessibilityHelp") as? String).flatMap { $0.isEmpty ? nil : $0 }
            let parts = [role, label.map { "label=\"\($0)\"" }, title.map { "title=\"\($0)\"" },
                         value.map { "value=\"\($0)\"" }, help.map { "help=\"\($0)\"" }].compactMap { $0 }
            if label != nil || title != nil || value != nil || depth < 3 {
                lines.append(String(repeating: "  ", count: depth) + parts.joined(separator: " "))
            }
            for child in (attribute(node, "accessibilityChildren") as? [Any]) ?? [] { walk(child, depth: depth + 1) }
        }
        for window in NSApp.windows where window.isVisible {
            lines.append("WINDOW \(window.identifier?.rawValue ?? "-") '\(window.title)'")
            walk(window, depth: 1)
        }
        try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }
}
