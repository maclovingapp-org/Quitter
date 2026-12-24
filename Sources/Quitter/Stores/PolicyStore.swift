import Foundation
import Observation
import QuitterCore

/// Owns Keep Open and Auto Quit rules, keyed by bundle identifier.
@Observable
final class PolicyStore {
    private(set) var policies: PolicySet {
        didSet {
            guard policies != oldValue else { return }
            persist()
            onChange?()
        }
    }

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let store: JSONFileStore<PolicySet>
    @ObservationIgnored private let writer = DispatchQueue(label: "com.macloving.quitter.policies", qos: .utility)

    init(url: URL = Paths.policiesFile) {
        store = JSONFileStore(url: url) { PolicySet() }
        let loaded = store.load()
        policies = loaded.value
        if loaded.recoveredFromCorruption {
            DiagnosticLog.error("Keep Open and Auto Quit rules were unreadable; starting with none. Original moved to \(loaded.quarantinedTo?.lastPathComponent ?? "(could not move)").")
        }
    }

    /// Waits for changes still being written. Called as Quitter quits.
    func flush() { writer.sync {} }

    private func persist() {
        let snapshot = policies
        let store = store
        writer.async {
            do { try store.save(snapshot) } catch { DiagnosticLog.error("Could not save rules: \(error.localizedDescription)") }
        }
    }

    // MARK: Keep Open

    var keepOpenRules: [KeepOpenRule] {
        policies.keepOpen.values.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    func keepOpenRule(for bundleIdentifier: String?) -> KeepOpenRule? {
        bundleIdentifier.flatMap { policies.keepOpen[$0] }
    }

    func setKeepOpen(_ app: AppReference, behavior: KeepOpenBehavior) {
        if var rule = policies.keepOpen[app.bundleIdentifier] {
            rule.behavior = behavior
            rule.displayName = app.name
            rule.bundlePath = app.bundlePath ?? rule.bundlePath
            policies.keepOpen[app.bundleIdentifier] = rule
        } else {
            policies.keepOpen[app.bundleIdentifier] = KeepOpenRule(bundleIdentifier: app.bundleIdentifier, displayName: app.name, bundlePath: app.bundlePath, behavior: behavior)
        }
    }

    func removeKeepOpen(_ bundleIdentifier: String) {
        policies.keepOpen[bundleIdentifier] = nil
    }

    // MARK: Auto Quit

    var autoQuitRules: [AutoQuitRule] {
        policies.autoQuit.values.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    func autoQuitRule(for bundleIdentifier: String?) -> AutoQuitRule? {
        bundleIdentifier.flatMap { policies.autoQuit[$0] }
    }

    func addAutoQuit(_ app: AppReference, minutes: Int = 60) {
        if policies.autoQuit[app.bundleIdentifier] != nil {
            policies.autoQuit[app.bundleIdentifier]?.isEnabled = true
            return
        }
        policies.autoQuit[app.bundleIdentifier] = AutoQuitRule(bundleIdentifier: app.bundleIdentifier, displayName: app.name, bundlePath: app.bundlePath, idleMinutes: minutes)
    }

    func updateAutoQuit(_ bundleIdentifier: String, _ change: (inout AutoQuitRule) -> Void) {
        guard var rule = policies.autoQuit[bundleIdentifier] else { return }
        change(&rule)
        rule.idleMinutes = AutoQuitDuration.clamp(rule.idleMinutes)
        policies.autoQuit[bundleIdentifier] = rule
    }

    func removeAutoQuit(_ bundleIdentifier: String) {
        policies.autoQuit[bundleIdentifier] = nil
    }
}

/// Enough information to create a rule for an app, running or not.
struct AppReference: Hashable, Sendable {
    var bundleIdentifier: String
    var name: String
    var bundlePath: String?

    init(bundleIdentifier: String, name: String, bundlePath: String?) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.bundlePath = bundlePath
    }

    init?(_ app: RunningApplication) {
        guard let id = app.bundleIdentifier else { return nil }
        self.init(bundleIdentifier: id, name: app.displayName, bundlePath: app.bundleURL?.path)
    }

    /// Reads an application bundle chosen in an open panel.
    init?(bundleURL: URL) {
        guard let bundle = Bundle(url: bundleURL), let id = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: bundleURL.path).replacingOccurrences(of: ".app", with: "")
        self.init(bundleIdentifier: id, name: name, bundlePath: bundleURL.path)
    }
}
