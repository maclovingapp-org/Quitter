import Foundation

/// Keeps a multi-selection honest as the running-app list changes.
public enum SelectionReconciler {
    /// Drops identities that are no longer running. A relaunched app has a new
    /// identity, so it is deliberately *not* reselected.
    public static func reconcile(
        _ selection: Set<ApplicationIdentity>,
        with apps: [RunningApplication]
    ) -> Set<ApplicationIdentity> {
        let live = Set(apps.lazy.filter { !$0.isTerminated }.map(\.id))
        return selection.intersection(live)
    }

    /// Everything in `visible` that makes sense to select in bulk: standard,
    /// unprotected apps. Background utilities must be picked one at a time.
    public static func selectAll(
        in visible: [RunningApplication],
        classifier: ApplicationClassifier
    ) -> Set<ApplicationIdentity> {
        Set(visible.filter { classifier.visibility(of: $0) == .standard && classifier.protection(of: $0) == nil }.map(\.id))
    }

    /// Whether a row's selection control is enabled.
    public static func isSelectable(_ app: RunningApplication, classifier: ApplicationClassifier) -> Bool {
        classifier.visibility(of: app) != .excluded && !classifier.isSelf(app)
    }

    /// Restores a persisted selection (bundle identifiers) onto the current list.
    public static func restore(bundleIdentifiers: [String], in apps: [RunningApplication], classifier: ApplicationClassifier) -> Set<ApplicationIdentity> {
        let wanted = Set(bundleIdentifiers)
        return Set(apps.filter { app in
            guard let id = app.bundleIdentifier, wanted.contains(id) else { return false }
            return isSelectable(app, classifier: classifier) && classifier.protection(of: app) == nil
        }.map(\.id))
    }

    /// Bundle identifiers to persist for "Restore last selection".
    public static func persistable(_ selection: Set<ApplicationIdentity>, in apps: [RunningApplication]) -> [String] {
        Array(Set(apps.filter { selection.contains($0.id) }.compactMap(\.bundleIdentifier))).sorted()
    }
}
