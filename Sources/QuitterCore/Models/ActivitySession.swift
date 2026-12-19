import Foundation

/// One app's line in an Activity session. Stores names and outcomes only —
/// never document names or other app content.
public struct ActivityEntry: Codable, Sendable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var bundleIdentifier: String?
    public var outcome: ActionOutcome
    public var skipReason: SkipReason?

    public init(id: UUID = UUID(), name: String, bundleIdentifier: String?, outcome: ActionOutcome, skipReason: SkipReason? = nil) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.outcome = outcome
        self.skipReason = skipReason
    }
}

/// A recorded manual or automatic action.
public struct ActivitySession: Codable, Sendable, Hashable, Identifiable {
    public var id: UUID
    public var date: Date
    public var trigger: ActionTrigger
    public var action: QuitAction
    public var entries: [ActivityEntry]

    public init(id: UUID = UUID(), date: Date = .now, trigger: ActionTrigger, action: QuitAction, entries: [ActivityEntry]) {
        self.id = id
        self.date = date
        self.trigger = trigger
        self.action = action
        self.entries = entries
    }

    public var summary: ActionSummary {
        ActionSummary(outcomes: entries.map { ($0.outcome, $0.skipReason) })
    }
}

/// The rolling on-device history.
public struct ActivityLog: Codable, Sendable, Equatable {
    public static let defaultLimit = 200

    public private(set) var sessions: [ActivitySession]
    public var limit: Int

    public init(sessions: [ActivitySession] = [], limit: Int = ActivityLog.defaultLimit) {
        self.sessions = sessions
        self.limit = limit
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try c.decodeIfPresent([ActivitySession].self, forKey: .sessions) ?? []
        limit = try c.decodeIfPresent(Int.self, forKey: .limit) ?? Self.defaultLimit
    }

    /// Inserts newest-first and trims to `limit`.
    public mutating func record(_ session: ActivitySession) {
        if let existing = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[existing] = session
        } else {
            sessions.insert(session, at: 0)
        }
        sessions.sort { $0.date > $1.date }
        if sessions.count > limit { sessions.removeLast(sessions.count - limit) }
    }

    public mutating func removeAll() { sessions.removeAll() }
}
