import AppKit
import Observation

/// Tracks whether the login session is actually in use: not asleep, screens on,
/// not locked, not switched to another user. Auto Quit pauses otherwise.
@Observable
final class SessionStateService {
    private(set) var isSystemAsleep = false
    private(set) var areScreensAsleep = false
    private(set) var isLocked = false
    private(set) var isSessionSwitchedOut = false
    /// When the session last became usable: Quitter launch (usually login), wake, or unlock.
    private(set) var activeSince = Date.now
    private(set) var lastResumeReason: ResumeReason = .launch

    enum ResumeReason: Equatable {
        case launch, wake, unlock
    }

    @ObservationIgnored var onChange: (() -> Void)?

    var isActive: Bool { !isSystemAsleep && !areScreensAsleep && !isLocked && !isSessionSwitchedOut }

    func systemWillSleep() { update { isSystemAsleep = true } }
    func systemDidWake() { update(resume: .wake) { isSystemAsleep = false } }
    func screensDidSleep() { update { areScreensAsleep = true } }
    func screensDidWake() { update(resume: .wake) { areScreensAsleep = false } }
    func screenLocked() { update { isLocked = true } }
    func screenUnlocked() { update(resume: .unlock) { isLocked = false } }
    func sessionResigned() { update { isSessionSwitchedOut = true } }
    func sessionBecameActive() { update(resume: .unlock) { isSessionSwitchedOut = false } }

    private func update(resume: ResumeReason? = nil, _ change: () -> Void) {
        let wasActive = isActive
        change()
        if !wasActive, isActive, let resume {
            activeSince = .now
            lastResumeReason = resume
            DiagnosticLog.info("Session active again (\(resume)); Auto Quit grace period restarted.")
        }
        onChange?()
    }
}
