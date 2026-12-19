import Foundation
import Observation
import ServiceManagement

/// Launch at Login through `SMAppService.mainApp`.
///
/// The real service status is always what the UI shows. Quitter registers only
/// when the person turns the option on, and never re-registers at launch.
@Observable
final class LaunchAtLoginService {
    enum State: Equatable {
        case enabled
        case disabled
        case requiresApproval
        case unavailable

        var title: String {
            switch self {
            case .enabled: "On"
            case .disabled: "Off"
            case .requiresApproval: "Waiting for approval in System Settings"
            case .unavailable: "Unavailable for this copy of Quitter"
            }
        }
    }

    private(set) var state: State = .disabled
    /// The last registration error, shown next to the toggle until the next attempt.
    private(set) var lastError: String?

    init() { refresh() }

    func refresh() {
        state = switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .notRegistered: .disabled
        case .requiresApproval: .requiresApproval
        // Reported for an app that has never been registered; registering
        // either succeeds or surfaces a specific error.
        case .notFound: .disabled
        @unknown default: .unavailable
        }
    }

    var isOn: Bool { state == .enabled || state == .requiresApproval }

    func setEnabled(_ enabled: Bool) {
        lastError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
                DiagnosticLog.info("Launch at Login registered.")
            } else {
                try SMAppService.mainApp.unregister()
                DiagnosticLog.info("Launch at Login unregistered.")
            }
        } catch {
            let nsError = error as NSError
            lastError = enabled
                ? "Couldn’t turn on Launch at Login: \(nsError.localizedDescription)"
                : "Couldn’t turn off Launch at Login: \(nsError.localizedDescription)"
            DiagnosticLog.error(lastError ?? "")
        }
        refresh()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
