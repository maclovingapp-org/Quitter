import Foundation
import Observation
import QuitterCore

/// One requested action and the observed state of each app in it.
@Observable
final class ActionRun: Identifiable {
    enum Phase: Equatable {
        /// Requests are being sent one by one; unsent ones can still be cancelled.
        case submitting
        /// All requests are out; waiting for apps to actually quit.
        case waiting
        /// Timed out or everything resolved. Late quits still update the result.
        case finished
    }

    enum ItemState: Equatable {
        case waiting
        case requested
        case done(ActionOutcome, SkipReason?)

        var outcome: ActionOutcome? {
            if case .done(let outcome, _) = self { return outcome }
            return nil
        }
    }

    struct Item: Identifiable, Equatable {
        var app: RunningApplication
        /// The operation actually performed: `.hide` for "Hide instead" rules.
        var kind: QuitAction
        var state: ItemState
        var id: ApplicationIdentity { app.id }
    }

    let id = UUID()
    let action: QuitAction
    let trigger: ActionTrigger
    let scope: RequestScope
    let startedAt = Date.now
    var items: [Item]
    var phase: Phase = .submitting
    @ObservationIgnored var cancelRequested = false

    init(action: QuitAction, trigger: ActionTrigger, scope: RequestScope, items: [Item]) {
        self.action = action
        self.trigger = trigger
        self.scope = scope
        self.items = items
    }

    var summary: ActionSummary {
        ActionSummary(outcomes: items.compactMap { item in
            if case .done(let outcome, let reason) = item.state { return (outcome, reason) }
            return nil
        })
    }

    var total: Int { items.count }
    var resolvedCount: Int { items.filter { $0.state.outcome != nil }.count }
    var submittedCount: Int { items.filter { $0.state != .waiting }.count }
    var outstanding: [Item] { items.filter { $0.state == .requested } }
    var attentionItems: [Item] { items.filter { $0.state.outcome?.needsAttention == true } }
    var isRunning: Bool { phase != .finished }

    func update(_ id: ApplicationIdentity, to state: ItemState) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = state
    }

    func item(_ id: ApplicationIdentity) -> Item? { items.first { $0.id == id } }

    /// Progress wording for the action surface.
    var progressTitle: String {
        let verb = switch action {
        case .quit: "Quitting"
        case .forceQuit: "Force quitting"
        case .hide: "Hiding"
        }
        switch phase {
        case .submitting:
            return "\(verb) \(min(submittedCount + 1, total)) of \(total)…"
        case .waiting:
            let n = outstanding.count
            return n == 1 ? "Waiting for 1 app…" : "Waiting for \(n) apps…"
        case .finished:
            return summary.headline
        }
    }

    /// A short description of the whole action, for the panel header.
    var statusLine: String {
        let verb = switch action {
        case .quit: "Quitting"
        case .forceQuit: "Force quitting"
        case .hide: "Hiding"
        }
        return total == 1 ? "\(verb) 1 app" : "\(verb) \(total) apps"
    }

    func activitySession() -> ActivitySession {
        ActivitySession(id: id, date: startedAt, trigger: trigger, action: action, entries: items.map { item in
            let (outcome, reason): (ActionOutcome, SkipReason?) = switch item.state {
            case .done(let o, let r): (o, r)
            case .requested: (.stillRunning, nil)
            case .waiting: (.cancelled, nil)
            }
            return ActivityEntry(name: item.app.displayName, bundleIdentifier: item.app.bundleIdentifier, outcome: outcome, skipReason: reason)
        })
    }
}
