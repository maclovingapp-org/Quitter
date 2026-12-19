import Foundation

public enum RunningAppSort: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case name, recentActivity, state
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .name: "Name"
        case .recentActivity: "Recent Activity"
        case .state: "State"
        }
    }
}

public enum RunningAppFilter: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case all, visible, hidden, keptOpen, background
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All Apps"
        case .visible: "Visible"
        case .hidden: "Hidden"
        case .keptOpen: "Kept Open"
        case .background: "Background"
        }
    }
}

/// The concise state shown on a row. Never conveyed by color alone.
public enum RowStatus: String, Sendable, Hashable {
    case quitting
    case needsAttention
    case protected
    case keptOpen
    case active
    case hidden

    public var title: String {
        switch self {
        case .quitting: "Quitting…"
        case .needsAttention: "Needs Attention"
        case .protected: "Protected"
        case .keptOpen: "Kept Open"
        case .active: "Active"
        case .hidden: "Hidden"
        }
    }

    public var systemImage: String {
        switch self {
        case .quitting: "hourglass"
        case .needsAttention: "exclamationmark.triangle.fill"
        case .protected: "lock.fill"
        case .keptOpen: "pin.fill"
        case .active: "circle.fill"
        case .hidden: "eye.slash"
        }
    }

    /// Lower sorts first under "State".
    var sortRank: Int {
        switch self {
        case .needsAttention: 0
        case .quitting: 1
        case .active: 2
        case .hidden: 4
        case .keptOpen: 5
        case .protected: 6
        }
    }
}

public enum RowStatusResolver {
    public static func status(
        for app: RunningApplication,
        pending: Bool,
        needsAttention: Bool,
        classifier: ApplicationClassifier,
        policies: PolicySet
    ) -> RowStatus? {
        if needsAttention { return .needsAttention }
        if pending { return .quitting }
        if classifier.protection(of: app) != nil { return .protected }
        if policies.keepOpenRule(for: app) != nil { return .keptOpen }
        if app.isActive { return .active }
        if app.isHidden { return .hidden }
        return nil
    }
}

/// Search, filter, and sort for the running-app lists.
public struct AppListQuery: Sendable {
    public var searchText: String
    public var filter: RunningAppFilter
    public var sort: RunningAppSort

    public init(searchText: String = "", filter: RunningAppFilter = .all, sort: RunningAppSort = .name) {
        self.searchText = searchText
        self.filter = filter
        self.sort = sort
    }

    public func apply(
        to apps: [RunningApplication],
        classifier: ApplicationClassifier,
        policies: PolicySet,
        lastActivation: [ApplicationIdentity: Date] = [:],
        status: (RunningApplication) -> RowStatus? = { _ in nil }
    ) -> [RunningApplication] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = apps.filter { app in
            let visibility = classifier.visibility(of: app)
            guard visibility != .excluded else { return false }
            switch filter {
            case .all: if visibility != .standard { return false }
            case .visible: if visibility != .standard || app.isHidden { return false }
            case .hidden: if visibility != .standard || !app.isHidden { return false }
            case .keptOpen: if policies.keepOpenRule(for: app) == nil { return false }
            case .background: if visibility != .background { return false }
            }
            guard !needle.isEmpty else { return true }
            let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
            return app.displayName.range(of: needle, options: options) != nil
                || (app.bundleIdentifier?.range(of: needle, options: options) != nil)
        }

        func byName(_ a: RunningApplication, _ b: RunningApplication) -> Bool {
            let order = a.displayName.localizedStandardCompare(b.displayName)
            return order == .orderedSame ? a.pid < b.pid : order == .orderedAscending
        }

        switch sort {
        case .name:
            return filtered.sorted(by: byName)
        case .recentActivity:
            return filtered.sorted { a, b in
                let da = a.isActive ? Date.distantFuture : (lastActivation[a.id] ?? a.launchDate ?? .distantPast)
                let db = b.isActive ? Date.distantFuture : (lastActivation[b.id] ?? b.launchDate ?? .distantPast)
                return da == db ? byName(a, b) : da > db
            }
        case .state:
            return filtered.sorted { a, b in
                let ra = status(a)?.sortRank ?? 3
                let rb = status(b)?.sortRank ?? 3
                return ra == rb ? byName(a, b) : ra < rb
            }
        }
    }
}
