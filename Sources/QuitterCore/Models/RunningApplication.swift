import Foundation

/// Mirrors `NSApplication.ActivationPolicy` without importing AppKit.
public enum ActivationKind: String, Sendable, Codable, Hashable {
    /// An ordinary app with a Dock icon and menu bar.
    case regular
    /// A UI element such as a menu-bar utility. Shown only under the Background filter.
    case accessory
    /// A faceless helper or daemon. Never shown.
    case prohibited
}

/// A value snapshot of one running application, taken on the main actor from
/// `NSRunningApplication` and safe to pass anywhere.
public struct RunningApplication: Identifiable, Hashable, Sendable {
    public var id: ApplicationIdentity
    public var bundleIdentifier: String?
    public var name: String
    public var bundleURL: URL?
    public var activation: ActivationKind
    public var isHidden: Bool
    public var isActive: Bool
    public var isTerminated: Bool
    public var launchDate: Date?

    public init(
        id: ApplicationIdentity,
        bundleIdentifier: String?,
        name: String,
        bundleURL: URL?,
        activation: ActivationKind,
        isHidden: Bool = false,
        isActive: Bool = false,
        isTerminated: Bool = false,
        launchDate: Date? = nil
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.bundleURL = bundleURL
        self.activation = activation
        self.isHidden = isHidden
        self.isActive = isActive
        self.isTerminated = isTerminated
        self.launchDate = launchDate
    }

    public var pid: Int32 { id.pid }

    /// A name that is never empty, falling back to the bundle identifier or PID.
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let bundleIdentifier, !bundleIdentifier.isEmpty { return bundleIdentifier }
        return "Process \(id.pid)"
    }
}
