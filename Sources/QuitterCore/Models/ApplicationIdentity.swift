import Foundation

/// Identifies one running process for the lifetime of this Quitter session.
///
/// The process identifier is the primary key. The launch date disambiguates the
/// rare case where macOS reuses a PID, and it guarantees that an app which quits
/// and relaunches mid-action is treated as a *new* process — never as the one
/// that just reported success.
///
/// Persisted policies never use this type; they use bundle identifiers.
public struct ApplicationIdentity: Hashable, Sendable, Codable, CustomStringConvertible {
    public let pid: Int32
    public let launchDate: Date?

    public init(pid: Int32, launchDate: Date?) {
        self.pid = pid
        self.launchDate = launchDate
    }

    public var description: String {
        if let launchDate {
            return "pid \(pid) @ \(launchDate.timeIntervalSinceReferenceDate)"
        }
        return "pid \(pid)"
    }
}
