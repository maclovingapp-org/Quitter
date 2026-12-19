import Foundation

/// How an app appears in Quitter's lists.
public enum ApplicationVisibility: Sendable, Hashable {
    /// A regular user app: listed by default.
    case standard
    /// A third-party menu-bar or UI-element app: listed only under the Background filter.
    case background
    /// Never listed: Quitter itself, helpers, daemons, and system agents.
    case excluded
}

/// Why an app can never be quit by Quitter.
public enum Protection: String, Sendable, Hashable {
    case quitter
    case system

    public var title: String {
        switch self {
        case .quitter: "Quitter"
        case .system: "Protected"
        }
    }
}

/// Decides which processes are shown and which are protected.
/// Conservative by design: anything uncertain is excluded rather than offered.
public struct ApplicationClassifier: Sendable {
    /// Core processes that must never be quit or force quit.
    public static let protectedBundleIdentifiers: Set<String> = [
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.systemuiserver",
        "com.apple.loginwindow",
        "com.apple.WindowServer",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.Spotlight",
        "com.apple.WindowManager",
        "com.apple.coreservices.uiagent",
        "com.apple.coreservices.UASharedPasteboardProgressUI",
        "com.apple.SecurityAgent",
        "com.apple.accessibility.universalAccessAuthWarn",
        "com.apple.TextInputMenuAgent",
        "com.apple.TextInputSwitcher",
        "com.apple.wallpaper.agent",
        "com.apple.dock.extra",
        "com.apple.screencaptureui",
        "com.apple.universalcontrol",
        "com.apple.backgroundtaskmanagement.agent",
    ]

    /// Process names protected even when the bundle identifier is missing.
    public static let protectedProcessNames: Set<String> = [
        "Finder", "Dock", "SystemUIServer", "loginwindow", "WindowServer", "Control Center",
    ]

    public let selfBundleIdentifier: String?
    public let selfPID: Int32

    public init(selfBundleIdentifier: String?, selfPID: Int32) {
        self.selfBundleIdentifier = selfBundleIdentifier
        self.selfPID = selfPID
    }

    public func isSelf(_ app: RunningApplication) -> Bool {
        if app.pid == selfPID { return true }
        if let selfBundleIdentifier, let id = app.bundleIdentifier, id == selfBundleIdentifier { return true }
        return false
    }

    public func protection(of app: RunningApplication) -> Protection? {
        if isSelf(app) { return .quitter }
        if let id = app.bundleIdentifier, Self.protectedBundleIdentifiers.contains(id) { return .system }
        if app.bundleIdentifier == nil, Self.protectedProcessNames.contains(app.name) { return .system }
        if let path = app.bundleURL?.path, path.hasPrefix("/System/Library/CoreServices/"), app.activation != .regular {
            return .system
        }
        return nil
    }

    public func visibility(of app: RunningApplication) -> ApplicationVisibility {
        if isSelf(app) || app.isTerminated { return .excluded }
        switch app.activation {
        case .prohibited:
            return .excluded
        case .regular:
            return .standard
        case .accessory:
            guard let url = app.bundleURL, url.pathExtension == "app" else { return .excluded }
            let path = url.path
            if path.hasPrefix("/System/") { return .excluded }
            if let id = app.bundleIdentifier, id.hasPrefix("com.apple.") { return .excluded }
            // Helpers nested inside another app bundle (login items, XPC UI agents).
            if path.dropLast(url.lastPathComponent.count).contains(".app/") { return .excluded }
            if protection(of: app) != nil { return .excluded }
            return .background
        }
    }

    /// Apps that may receive a quit request at all.
    public func canQuit(_ app: RunningApplication) -> Bool {
        protection(of: app) == nil && visibility(of: app) != .excluded
    }

    /// Apps whose windows can be hidden. Menu-bar utilities have none.
    public func canHide(_ app: RunningApplication) -> Bool {
        !isSelf(app) && app.activation == .regular
    }
}
