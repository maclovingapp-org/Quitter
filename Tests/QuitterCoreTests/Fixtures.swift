import Foundation
@testable import QuitterCore

/// Builders for fake app snapshots. Tests never touch real processes.
enum Fake {
    static let selfPID: Int32 = 999
    static let selfBundleID = "com.macloving.quitter"
    static let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static let classifier = ApplicationClassifier(selfBundleIdentifier: selfBundleID, selfPID: selfPID)

    static func app(
        _ name: String,
        pid: Int32,
        bundleID: String? = nil,
        path: String? = nil,
        activation: ActivationKind = .regular,
        hidden: Bool = false,
        active: Bool = false,
        terminated: Bool = false,
        launched: Date? = epoch
    ) -> RunningApplication {
        let id = bundleID ?? "com.example.\(name.lowercased().replacingOccurrences(of: " ", with: ""))"
        let url = URL(fileURLWithPath: path ?? "/Applications/\(name).app")
        return RunningApplication(
            id: ApplicationIdentity(pid: pid, launchDate: launched),
            bundleIdentifier: id,
            name: name,
            bundleURL: url,
            activation: activation,
            isHidden: hidden,
            isActive: active,
            isTerminated: terminated,
            launchDate: launched
        )
    }

    static let notes = app("Notes Pad", pid: 101)
    static let editor = app("Editor", pid: 102)
    static let browser = app("Browser", pid: 103, hidden: true)
    static let finder = app("Finder", pid: 104, bundleID: "com.apple.finder", path: "/System/Library/CoreServices/Finder.app")
    static let quitter = app("Quitter", pid: selfPID, bundleID: selfBundleID, activation: .accessory)
    static let menuUtility = app("Menu Utility", pid: 105, activation: .accessory)
    static let appleAgent = app("Siri Agent", pid: 106, bundleID: "com.apple.siri.agent", path: "/System/Library/CoreServices/Siri.app", activation: .accessory)
    static let nestedHelper = app("Helper", pid: 107, path: "/Applications/Big.app/Contents/Library/LoginItems/Helper.app", activation: .accessory)
    static let daemon = app("daemon", pid: 108, activation: .prohibited)
    static let dock = app("Dock", pid: 109, bundleID: "com.apple.dock", path: "/System/Library/CoreServices/Dock.app", activation: .accessory)
}
