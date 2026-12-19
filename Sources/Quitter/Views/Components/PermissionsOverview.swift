import AppKit
import SwiftUI

/// Explains, honestly, what system access Quitter uses.
///
/// Quitter needs no special permissions: it lists apps with `NSWorkspace`,
/// asks them to quit with the standard quit request every Mac app handles,
/// and registers shortcuts directly with macOS. Two optional features involve
/// a macOS approval — Launch at Login and Auto Quit notifications — and each
/// shows its live status plus exact steps to allow it.
struct PermissionsOverview: View {
    @Environment(AppModel.self) private var model
    /// Tighter spacing for the Settings window.
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 18) {
            summary

            section("Not needed — and never requested") {
                ForEach(NotNeeded.allCases) { item in
                    PermissionCard(symbol: item.symbol, tint: .green, title: item.title, detail: item.reason) {
                        StatusPill(text: "Not needed", systemImage: "checkmark", tint: .green)
                    }
                }
            }

            section("Optional — only if you turn the feature on") {
                loginItemCard
                notificationsCard
            }

            section("Adding Quitter to an allow list") {
                allowListCard
            }
        }
        .task { await model.notifier.refreshStatus() }
        .onAppear { model.launchAtLogin.refresh() }
    }

    // MARK: Summary

    private var summary: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: compact ? 26 : 32))
                .foregroundStyle(.white, .green)
                .symbolRenderingMode(.palette)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Quitter works without special permissions")
                    .font(compact ? .headline : .title3.weight(.semibold))
                Text("It asks apps to quit the same way choosing Quit from the app’s own menu does, so each app can save your work first. macOS allows this for every app without extra access.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 6) { content() }
        }
    }

    // MARK: Optional: Launch at Login

    private var loginItemCard: some View {
        let launch = model.launchAtLogin
        let (text, tint, symbol): (String, Color, String) = switch launch.state {
        case .enabled: ("Allowed", .green, "checkmark")
        case .requiresApproval: ("Needs approval", .orange, "exclamationmark")
        case .disabled: ("Off", .secondary, "minus")
        case .unavailable: ("Unavailable", .orange, "exclamationmark")
        }
        return PermissionCard(
            symbol: "power.circle",
            tint: Theme.accent,
            title: "Login Items — for Launch at Login",
            detail: "Only if you want Quitter in your menu bar after restarting. macOS may ask you to allow it to run in the background.",
            steps: launch.state == .requiresApproval || launch.state == .enabled ? [
                "Open System Settings → General → Login Items & Extensions.",
                "Under “Allow in the Background”, turn on Quitter.",
                "Come back here; the status updates on its own.",
            ] : [],
            action: ("Open Login Items", { launch.openLoginItemsSettings() })
        ) {
            StatusPill(text: text, systemImage: symbol, tint: tint)
        }
    }

    // MARK: Optional: Notifications

    private var notificationsCard: some View {
        let status = model.notifier.status
        let wants = model.settings.settings.notifyAutomationFailures
        let (text, tint, symbol): (String, Color, String) = switch status {
        case .allowed: ("Allowed", .green, "checkmark")
        case .denied: (wants ? "Blocked" : "Off", wants ? .orange : .secondary, wants ? "exclamationmark" : "minus")
        case .notDetermined, .unknown: ("Not asked", .secondary, "minus")
        }
        return PermissionCard(
            symbol: "bell.badge",
            tint: .orange,
            title: "Notifications — for Auto Quit alerts",
            detail: "Only used to tell you when an app stays open after Auto Quit asks it to quit. Quitter asks macOS for permission when you turn the alert on, never before.",
            steps: status == .denied && wants ? [
                "Open System Settings → Notifications.",
                "Choose Quitter in the list.",
                "Turn on “Allow notifications”.",
            ] : [],
            action: ("Open Notifications", { Self.openNotificationSettings() })
        ) {
            StatusPill(text: text, systemImage: symbol, tint: tint)
        }
    }

    static func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? "com.macloving.quitter"
        let urls = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)",
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }

    // MARK: Allow lists

    private var allowListCard: some View {
        let path = Bundle.main.bundleURL.path
        return PermissionCard(
            symbol: "list.bullet.rectangle",
            tint: .indigo,
            title: "Security or device-management tools",
            detail: "Quitter’s only network use is checking macloving.app for updates and downloading them, so a firewall only needs to allow macloving.app. If your organization’s security tool asks you to approve apps, add Quitter using the details below.",
            steps: [
                "App: \(path)",
                "Bundle identifier: \(Bundle.main.bundleIdentifier ?? "com.macloving.quitter")",
                "It only needs to run; it needs no additional access.",
            ],
            action: ("Show in Finder", { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) })
        ) {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(path, forType: .string)
            } label: {
                Label("Copy Path", systemImage: "doc.on.doc")
            }
            .controlSize(.small)
            .help("Copy Quitter’s location")
        }
    }
}

/// Permissions Quitter deliberately does without, and why.
private enum NotNeeded: String, CaseIterable, Identifiable {
    case accessibility, automation, inputMonitoring, screenRecording, fullDiskAccess

    var id: String { rawValue }

    var title: String {
        switch self {
        case .accessibility: "Accessibility"
        case .automation: "Automation"
        case .inputMonitoring: "Input Monitoring"
        case .screenRecording: "Screen Recording"
        case .fullDiskAccess: "Full Disk Access"
        }
    }

    var symbol: String {
        switch self {
        case .accessibility: "accessibility"
        case .automation: "gearshape.2"
        case .inputMonitoring: "keyboard"
        case .screenRecording: "rectangle.dashed.badge.record"
        case .fullDiskAccess: "internaldrive"
        }
    }

    var reason: String {
        switch self {
        case .accessibility: "Quitter never clicks or types for you. It sends the standard quit request instead of pressing ⌘Q."
        case .automation: "No AppleScript and no controlling other apps. The quit request is built into every Mac app."
        case .inputMonitoring: "Shortcuts are registered directly with macOS. Quitter never sees any other keys you press."
        case .screenRecording: "Quitter never looks at your screen or window contents."
        case .fullDiskAccess: "Quitter never reads your files. Its settings live in its own folder."
        }
    }
}

/// One permission row: icon, explanation, status, optional steps and a button.
struct PermissionCard<Accessory: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    var steps: [String] = []
    var action: (String, () -> Void)?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                accessory()
            }
            if !steps.isEmpty || action != nil {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(index + 1)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 15, height: 15)
                                .background(tint, in: Circle())
                                .accessibilityHidden(true)
                            Text(step)
                                .font(.caption)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Step \(index + 1): \(step)")
                    }
                    if let action {
                        Button(action.0, action: action.1)
                            .controlSize(.small)
                            .padding(.top, 2)
                    }
                }
                .padding(.leading, 38)
            }
        }
        .padding(10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// A small status capsule: icon plus text, never color alone.
struct StatusPill: View {
    let text: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label {
            Text(text).foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tint)
        }
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.13), in: Capsule())
            .fixedSize()
    }
}
