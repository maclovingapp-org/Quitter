import Foundation

extension ShortcutAction: CodingKeyRepresentable {}

public enum MenuBarClickBehavior: String, Codable, Sendable, CaseIterable, Hashable {
    /// Recommended: clicking the icon opens the panel.
    case openPanel
    /// Advanced: clicking asks the selected (or default) apps to quit, then shows the result.
    case quitImmediately

    public var title: String {
        switch self {
        case .openPanel: "Open the Quitter panel"
        case .quitImmediately: "Quit selected apps immediately"
        }
    }
}

public enum AppearancePreference: String, Codable, Sendable, CaseIterable, Hashable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

public enum ControlRoomDestination: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case runningApps, autoQuit, keepOpen, activity
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .runningApps: "Running Apps"
        case .autoQuit: "Auto Quit"
        case .keepOpen: "Keep Open"
        case .activity: "Activity"
        }
    }

    public var systemImage: String {
        switch self {
        case .runningApps: "macwindow.on.rectangle"
        case .autoQuit: "timer"
        case .keepOpen: "pin"
        case .activity: "clock.arrow.circlepath"
        }
    }
}

/// Every persisted preference. Decoding is field-by-field tolerant, so a file
/// from an older or newer version — or with one bad value — still loads.
public struct AppSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding = false
    /// The guide version last completed. Raised when the guide gains something
    /// everyone should see once (version 2 added the Permissions page).
    public var onboardingVersion = 0
    public static let currentOnboardingVersion = 2
    public var menuBarClickBehavior: MenuBarClickBehavior = .openPanel
    public var showMenuBarIcon = true
    public var showDockIcon = false
    public var showMenuBarCount = false
    public var confirmSingleForceQuit = false
    public var confirmLargeQuit = false
    /// Quit All asks once before sending requests. Turn off for true one-click quitting.
    public var confirmQuitAll = true
    /// Quit All leaves the app you're using open.
    public var quitAllSparesFrontmost = true
    public var largeQuitThreshold = 6
    public var restoreLastSelection = false
    public var lastSelectionBundleIDs: [String] = []
    public var appearance: AppearancePreference = .system
    public var reduceMotion = false
    public var shortcuts: [ShortcutAction: KeyShortcut] = [.showQuitter: .defaultShowQuitter]
    public var autoQuitEnabled = false
    public var autoQuitGraceMinutes = 5
    public var notifyAutomationFailures = false

    // Restorable UI choices
    public var controlRoomDestination: ControlRoomDestination = .runningApps
    public var runningSort: RunningAppSort = .name
    public var runningFilter: RunningAppFilter = .all
    public var showInspector = true

    public static let graceOptions = [1, 2, 5, 10, 15]

    public init() {}

    /// Whether the first-run guide should be shown at launch.
    public var needsOnboarding: Bool {
        !hasCompletedOnboarding || onboardingVersion < Self.currentOnboardingVersion
    }

    public mutating func markOnboardingComplete() {
        hasCompletedOnboarding = true
        onboardingVersion = Self.currentOnboardingVersion
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        hasCompletedOnboarding = v(.hasCompletedOnboarding, d.hasCompletedOnboarding)
        onboardingVersion = v(.onboardingVersion, d.onboardingVersion)
        menuBarClickBehavior = v(.menuBarClickBehavior, d.menuBarClickBehavior)
        showMenuBarIcon = v(.showMenuBarIcon, d.showMenuBarIcon)
        showDockIcon = v(.showDockIcon, d.showDockIcon)
        showMenuBarCount = v(.showMenuBarCount, d.showMenuBarCount)
        confirmSingleForceQuit = v(.confirmSingleForceQuit, d.confirmSingleForceQuit)
        confirmLargeQuit = v(.confirmLargeQuit, d.confirmLargeQuit)
        confirmQuitAll = v(.confirmQuitAll, d.confirmQuitAll)
        quitAllSparesFrontmost = v(.quitAllSparesFrontmost, d.quitAllSparesFrontmost)
        largeQuitThreshold = max(2, v(.largeQuitThreshold, d.largeQuitThreshold))
        restoreLastSelection = v(.restoreLastSelection, d.restoreLastSelection)
        lastSelectionBundleIDs = v(.lastSelectionBundleIDs, d.lastSelectionBundleIDs)
        appearance = v(.appearance, d.appearance)
        reduceMotion = v(.reduceMotion, d.reduceMotion)
        shortcuts = v(.shortcuts, d.shortcuts)
        autoQuitEnabled = v(.autoQuitEnabled, d.autoQuitEnabled)
        autoQuitGraceMinutes = min(max(v(.autoQuitGraceMinutes, d.autoQuitGraceMinutes), 1), 60)
        notifyAutomationFailures = v(.notifyAutomationFailures, d.notifyAutomationFailures)
        controlRoomDestination = v(.controlRoomDestination, d.controlRoomDestination)
        runningSort = v(.runningSort, d.runningSort)
        runningFilter = v(.runningFilter, d.runningFilter)
        showInspector = v(.showInspector, d.showInspector)
        // The menu-bar icon and Dock icon can never both be hidden.
        if !showMenuBarIcon { showDockIcon = true }
    }
}
