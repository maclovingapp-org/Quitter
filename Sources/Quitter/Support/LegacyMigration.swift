import Foundation

/// Before its first public release Quitter was `app.macloving.Quitter`, and before
/// that "TidyQuit" (`app.macloving.TidyQuit`). On first launch, copy the newest of
/// those builds' settings, rules, and history so nothing is lost. The old folders
/// are left untouched.
nonisolated enum LegacyMigration {
    /// Newest first: the first folder that exists is the one copied.
    static let legacyBundleIdentifiers = ["app.macloving.Quitter", "app.macloving.TidyQuit"]
    static let files = ["Settings.json", "Policies.json", "Activity.json"]

    static func runIfNeeded() {
        guard ProcessInfo.processInfo.environment["QUITTER_DATA_DIR"] == nil else { return }
        let fm = FileManager.default
        let target = Paths.dataDirectory
        guard !fm.fileExists(atPath: target.appendingPathComponent("Settings.json").path),
              !fm.fileExists(atPath: target.appendingPathComponent("Policies.json").path),
              let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return }
        guard let legacy = legacyBundleIdentifiers
            .map({ base.appendingPathComponent($0, isDirectory: true) })
            .first(where: { fm.fileExists(atPath: $0.path) })
        else { return }
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        var copied: [String] = []
        for name in files {
            let from = legacy.appendingPathComponent(name)
            guard fm.fileExists(atPath: from.path) else { continue }
            guard var data = try? Data(contentsOf: from) else { continue }
            // The "Show TidyQuit" shortcut is now "Show Quitter".
            if name == "Settings.json", let text = String(data: data, encoding: .utf8) {
                data = Data(text.replacingOccurrences(of: "\"showTidyQuit\"", with: "\"showQuitter\"").utf8)
            }
            if (try? data.write(to: target.appendingPathComponent(name), options: .atomic)) != nil { copied.append(name) }
        }
        if !copied.isEmpty {
            DiagnosticLog.info("Migrated \(copied.joined(separator: ", ")) from \(legacy.lastPathComponent).")
        }
    }
}
