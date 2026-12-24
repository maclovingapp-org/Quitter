import Foundation
import Observation
import QuitterCore

/// The rolling, on-device Activity history.
@Observable
final class ActivityStore {
    private(set) var log: ActivityLog

    @ObservationIgnored private let store: JSONFileStore<ActivityLog>
    @ObservationIgnored private let writer = DispatchQueue(label: "com.macloving.quitter.activity", qos: .utility)

    init(url: URL = Paths.activityFile) {
        store = JSONFileStore(url: url) { ActivityLog() }
        let loaded = store.load()
        log = loaded.value
        if loaded.recoveredFromCorruption {
            DiagnosticLog.error("Activity history was unreadable; starting fresh. Original moved to \(loaded.quarantinedTo?.lastPathComponent ?? "(could not move)").")
        }
    }

    var sessions: [ActivitySession] { log.sessions }

    /// Adds a session, or replaces it when the same session is updated with late results.
    func record(_ session: ActivitySession) {
        log.record(session)
        persist()
    }

    func clear() {
        log.removeAll()
        persist()
        DiagnosticLog.info("Activity history cleared.")
    }

    /// Waits for changes still being written. Called as Quitter quits.
    func flush() { writer.sync {} }

    private func persist() {
        let snapshot = log
        let store = store
        writer.async {
            do { try store.save(snapshot) } catch { DiagnosticLog.error("Could not save activity: \(error.localizedDescription)") }
        }
    }
}
