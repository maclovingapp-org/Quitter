import Foundation

/// Local on-disk locations. Everything Quitter stores lives here and nowhere else.
nonisolated enum Paths {
    static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.macloving.quitter"

    /// `~/Library/Application Support/com.macloving.quitter`, or the directory in
    /// `QUITTER_DATA_DIR` when set (used for clean-slate QA runs).
    static let dataDirectory: URL = {
        if let override = ProcessInfo.processInfo.environment["QUITTER_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(bundleIdentifier, isDirectory: true)
    }()

    static var settingsFile: URL { dataDirectory.appendingPathComponent("Settings.json") }
    static var policiesFile: URL { dataDirectory.appendingPathComponent("Policies.json") }
    static var activityFile: URL { dataDirectory.appendingPathComponent("Activity.json") }
    static var logsDirectory: URL { dataDirectory.appendingPathComponent("Logs", isDirectory: true) }
    static var logFile: URL { logsDirectory.appendingPathComponent("Quitter.log") }
}
