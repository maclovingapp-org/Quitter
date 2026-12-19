import Foundation
import Observation
@preconcurrency import UserNotifications

/// Local notifications, used only for meaningful Auto Quit failures and only
/// after the person turns them on. Permission is requested at that moment.
@Observable
final class NotificationService {
    enum Status: Equatable {
        case unknown, notDetermined, allowed, denied
    }

    private(set) var status: Status = .unknown

    func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        status = switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: .allowed
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .unknown
        }
    }

    /// Asks macOS for permission. Returns whether notifications can be shown.
    func requestPermission() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
            await refreshStatus()
            return granted
        } catch {
            DiagnosticLog.error("Notification permission request failed: \(error.localizedDescription)")
            await refreshStatus()
            return false
        }
    }

    func notifyAutomationDeclined(appNames: [String]) {
        guard !appNames.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = appNames.count == 1 ? "\(appNames[0]) stayed open" : "\(appNames.count) apps stayed open"
        content.body = "Auto Quit asked normally and the app didn’t quit — it may be waiting for you to save. Quitter won’t ask again until you use it."
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { DiagnosticLog.error("Could not post notification: \(error.localizedDescription)") }
        }
    }
}
