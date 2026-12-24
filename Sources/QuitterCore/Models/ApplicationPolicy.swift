import Foundation

/// What a Keep Open rule does when a bulk or automated quit reaches the app.
public enum KeepOpenBehavior: String, Codable, Sendable, CaseIterable, Hashable {
    case keepRunning
    case hideInstead

    public var title: String {
        switch self {
        case .keepRunning: "Keep running"
        case .hideInstead: "Hide instead of quitting"
        }
    }

    public var shortTitle: String {
        switch self {
        case .keepRunning: "Keep running"
        case .hideInstead: "Hide instead"
        }
    }
}

/// A persisted Keep Open rule. Keyed by bundle identifier so it survives relaunches
/// and applies to apps that are not running right now.
public struct KeepOpenRule: Codable, Sendable, Hashable, Identifiable {
    public var bundleIdentifier: String
    /// Cached so the rule stays readable when the app is not running.
    public var displayName: String
    /// Cached bundle location used to load an icon when the app is not running.
    public var bundlePath: String?
    public var behavior: KeepOpenBehavior
    public var dateAdded: Date

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, displayName: String, bundlePath: String?, behavior: KeepOpenBehavior = .keepRunning, dateAdded: Date = .now) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.bundlePath = bundlePath
        self.behavior = behavior
        self.dateAdded = dateAdded
    }

    /// Only the bundle identifier is essential. Anything else unreadable (a behavior from a newer
    /// version, say) falls back to the safest choice: keep the app running.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleIdentifier = try c.decode(String.self, forKey: .bundleIdentifier)
        displayName = (try? c.decode(String.self, forKey: .displayName)) ?? bundleIdentifier
        bundlePath = try? c.decodeIfPresent(String.self, forKey: .bundlePath)
        behavior = (try? c.decode(KeepOpenBehavior.self, forKey: .behavior)) ?? .keepRunning
        dateAdded = (try? c.decode(Date.self, forKey: .dateAdded)) ?? .now
    }
}

/// A per-app opt-in to inactivity-based quitting. Always uses a normal quit.
public struct AutoQuitRule: Codable, Sendable, Hashable, Identifiable {
    public var bundleIdentifier: String
    public var displayName: String
    public var bundlePath: String?
    /// Minutes the app must go without becoming frontmost before Quitter asks it to quit.
    public var idleMinutes: Int
    public var isEnabled: Bool
    public var dateAdded: Date

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, displayName: String, bundlePath: String?, idleMinutes: Int = 60, isEnabled: Bool = true, dateAdded: Date = .now) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.bundlePath = bundlePath
        self.idleMinutes = AutoQuitDuration.clamp(idleMinutes)
        self.isEnabled = isEnabled
        self.dateAdded = dateAdded
    }

    /// Clamped here too: the value can come straight from the file, and zero would mean "quit now".
    public var idleInterval: TimeInterval { TimeInterval(AutoQuitDuration.clamp(idleMinutes)) * 60 }
}

/// Everything Quitter persists about specific apps.
public struct PolicySet: Codable, Sendable, Equatable {
    public var keepOpen: [String: KeepOpenRule]
    public var autoQuit: [String: AutoQuitRule]

    public init(keepOpen: [String: KeepOpenRule] = [:], autoQuit: [String: AutoQuitRule] = [:]) {
        self.keepOpen = keepOpen
        self.autoQuit = autoQuit
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Rule by rule: one unreadable rule must not take the others with it, because an app whose
        // Keep Open rule is lost would be quit by the next Quit All.
        keepOpen = try c.decodeIfPresent([String: Tolerant<KeepOpenRule>].self, forKey: .keepOpen)?.compactMapValues(\.value) ?? [:]
        autoQuit = try c.decodeIfPresent([String: Tolerant<AutoQuitRule>].self, forKey: .autoQuit)?.compactMapValues(\.value) ?? [:]
    }

    private struct Tolerant<Rule: Decodable>: Decodable {
        var value: Rule?
        init(from decoder: any Decoder) throws { value = try? Rule(from: decoder) }
    }

    public func keepOpenRule(for app: RunningApplication) -> KeepOpenRule? {
        guard let id = app.bundleIdentifier else { return nil }
        return keepOpen[id]
    }

    public func autoQuitRule(for app: RunningApplication) -> AutoQuitRule? {
        guard let id = app.bundleIdentifier else { return nil }
        return autoQuit[id]
    }
}

/// Preset idle durations for Auto Quit, plus validation for custom values.
public enum AutoQuitDuration {
    public static let presets: [Int] = [15, 30, 60, 120, 240]
    public static let minimumMinutes = 1
    public static let maximumMinutes = 24 * 60

    public static func clamp(_ minutes: Int) -> Int {
        min(max(minutes, minimumMinutes), maximumMinutes)
    }

    public static func label(minutes: Int) -> String {
        switch minutes {
        case ..<60: return minutes == 1 ? "1 minute" : "\(minutes) minutes"
        case 60: return "1 hour"
        default:
            if minutes % 60 == 0 { return "\(minutes / 60) hours" }
            let h = minutes / 60, m = minutes % 60
            return "\(h) hr \(m) min"
        }
    }
}
