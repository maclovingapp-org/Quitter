import Foundation

/// Why an app was left out of an action.
public enum SkipReason: String, Codable, Sendable, Hashable {
    case isQuitter
    case protected
    case keptOpen
    case notRunning
    case cannotHide
    case notEligible

    public var title: String {
        switch self {
        case .isQuitter: "Quitter itself"
        case .protected: "Protected by macOS"
        case .keptOpen: "Kept Open"
        case .notRunning: "Already closed"
        case .cannotHide: "Has no windows to hide"
        case .notEligible: "Not eligible"
        }
    }
}

/// The observed result for one app in one action. Reflects what actually
/// happened, not merely that a request was sent.
public enum ActionOutcome: String, Codable, Sendable, Hashable {
    case quit
    case forceQuit
    case hidden
    case skipped
    case cancelled
    case stillRunning
    case failed

    public var title: String {
        switch self {
        case .quit: "Quit"
        case .forceQuit: "Force quit"
        case .hidden: "Hidden"
        case .skipped: "Skipped"
        case .cancelled: "Cancelled"
        case .stillRunning: "Still running"
        case .failed: "Failed"
        }
    }

    public var needsAttention: Bool { self == .stillRunning || self == .failed }
    public var isClosed: Bool { self == .quit || self == .forceQuit }
}

/// Aggregate counts for a finished action, with the short phrases shown on the
/// action surface ("5 apps closed", "2 need attention", "1 was kept open").
public struct ActionSummary: Equatable, Sendable {
    public var closed = 0
    /// How many of `closed` needed Force Quit.
    public var forceQuit = 0
    public var hidden = 0
    public var needsAttention = 0
    public var keptOpen = 0
    public var skipped = 0
    public var cancelled = 0

    public init() {}

    public init(outcomes: [(ActionOutcome, SkipReason?)]) {
        for (outcome, reason) in outcomes {
            switch outcome {
            case .quit: closed += 1
            case .forceQuit:
                closed += 1
                forceQuit += 1
            case .hidden: hidden += 1
            case .stillRunning, .failed: needsAttention += 1
            case .cancelled: cancelled += 1
            case .skipped:
                if reason == .keptOpen { keptOpen += 1 } else { skipped += 1 }
            }
        }
    }

    public var total: Int { closed + hidden + needsAttention + keptOpen + skipped + cancelled }

    /// Ordered, non-empty phrases describing the result.
    public var phrases: [String] {
        var out: [String] = []
        if closed > 0 { out.append(closed == 1 ? "1 app closed" : "\(closed) apps closed") }
        // Called out when a normal quit only finished after an explicit Force Quit.
        if forceQuit > 0 && forceQuit < closed { out.append("\(forceQuit) by Force Quit") }
        if hidden > 0 { out.append(hidden == 1 ? "1 app hidden" : "\(hidden) apps hidden") }
        if needsAttention > 0 { out.append(needsAttention == 1 ? "1 needs attention" : "\(needsAttention) need attention") }
        if keptOpen > 0 { out.append(keptOpen == 1 ? "1 was kept open" : "\(keptOpen) were kept open") }
        if skipped > 0 { out.append(skipped == 1 ? "1 skipped" : "\(skipped) skipped") }
        if cancelled > 0 { out.append(cancelled == 1 ? "1 cancelled" : "\(cancelled) cancelled") }
        return out
    }

    /// The single most important line for a compact surface.
    public var headline: String {
        if total == 0 { return "Nothing to do" }
        if needsAttention > 0, closed == 0, hidden == 0 {
            return needsAttention == 1 ? "1 needs attention" : "\(needsAttention) need attention"
        }
        return phrases.first ?? "Done"
    }

    public var isClean: Bool { needsAttention == 0 }
}
