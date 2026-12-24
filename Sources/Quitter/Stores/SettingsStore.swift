import Foundation
import Observation
import QuitterCore

/// Owns `AppSettings`. Every change is written atomically off the main thread.
@Observable
final class SettingsStore {
    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            persist()
            onChange?(oldValue, settings)
        }
    }

    /// Set when the settings file could not be read at launch and defaults were used.
    private(set) var recoveredFromCorruption = false

    @ObservationIgnored var onChange: ((AppSettings, AppSettings) -> Void)?
    @ObservationIgnored private let store: JSONFileStore<AppSettings>
    @ObservationIgnored private let writer = DispatchQueue(label: "com.macloving.quitter.settings", qos: .utility)

    init(url: URL = Paths.settingsFile) {
        store = JSONFileStore(url: url) { AppSettings() }
        let loaded = store.load()
        settings = loaded.value
        recoveredFromCorruption = loaded.recoveredFromCorruption
        if loaded.recoveredFromCorruption {
            DiagnosticLog.error("Settings were unreadable; using defaults. Original moved to \(loaded.quarantinedTo?.lastPathComponent ?? "(could not move)").")
        }
    }

    /// Waits for changes still being written. Called as Quitter quits.
    func flush() { writer.sync {} }

    private func persist() {
        let snapshot = settings
        let store = store
        writer.async {
            do { try store.save(snapshot) } catch { DiagnosticLog.error("Could not save settings: \(error.localizedDescription)") }
        }
    }

    func shortcut(for action: ShortcutAction) -> KeyShortcut? { settings.shortcuts[action] }

    func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        settings.shortcuts[action] = shortcut
    }
}
