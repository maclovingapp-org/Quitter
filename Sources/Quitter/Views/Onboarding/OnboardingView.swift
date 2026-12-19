import SwiftUI
import QuitterCore

/// A short first-run guide: four calm pages, no carousel.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.motion) private var motion

    var body: some View {
        let onboarding = model.onboarding
        VStack(spacing: 0) {
            Group {
                switch onboarding.page {
                case .welcome: WelcomePage()
                case .clickBehavior: ClickBehaviorPage()
                case .shortcut: ShortcutPage()
                case .permissions: PermissionsPage()
                case .automation: FinishPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 40)
            .padding(.top, 36)
            .transition(.opacity)
            .id(onboarding.page)

            footer(onboarding)
        }
        .frame(width: 600, height: 520)
        .animation(motion.standard, value: onboarding.page)
        // Closing the guide counts as finishing it; it never reappears on its own.
        .onDisappear {
            if model.settings.settings.needsOnboarding {
                model.settings.settings.markOnboardingComplete()
            }
        }
    }

    private func footer(_ onboarding: OnboardingStore) -> some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(OnboardingStore.Page.allCases, id: \.self) { page in
                    Circle()
                        .fill(page == onboarding.page ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.quaternary))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(onboarding.page.rawValue + 1) of \(OnboardingStore.Page.allCases.count)")

            Spacer()
            if !onboarding.isFirst {
                Button("Back") { onboarding.back() }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
            }
            if onboarding.isLast {
                Button("Open Control Room") {
                    model.completeOnboarding()
                    model.windows.openControlRoom()
                }
                Button("Finish") {
                    model.completeOnboarding()
                    NSApp.setActivationPolicy(model.settings.settings.showDockIcon ? .regular : .accessory)
                    model.statusItem?.showPanel(activating: true)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            } else {
                Button("Continue") { onboarding.next() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .background(.bar)
    }
}

private struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Quitter")
                    .font(.largeTitle.weight(.semibold))
                Text("A clear desk for your Mac.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 12) {
                point("rectangle.stack.badge.minus", "Quit every open app in one click with Quit All, or pick just the ones you want.")
                point("hand.raised", "Asks apps to quit the normal way, so each one can save your work or ask you first.")
                point("pin", "Keep the apps you always need running, and hide others instead of quitting them.")
                point("lock.shield", "Everything stays on this Mac. No accounts, no analytics, no special permissions.")
            }
            .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 22)
        }
    }
}

private struct ClickBehaviorPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: "When you click the menu-bar icon",
                       subtitle: "Quitter lives in the menu bar. Choose what a click does. You can change this later in Settings.")
            Picker("Menu-bar click", selection: model.setting(\.menuBarClickBehavior)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open the Quitter panel (recommended)")
                    Text("See your open apps, pick some, then quit or hide them.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .tag(MenuBarClickBehavior.openPanel)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Quit selected apps immediately")
                    Text("For advanced use. One click asks your selected apps — or every app not kept open — to quit.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .tag(MenuBarClickBehavior.quitImmediately)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if model.settings.settings.menuBarClickBehavior == .quitImmediately {
                Label("Apps still get to save your work, and Keep Open rules apply. Right-click the icon to open the panel.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.warning)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ShortcutPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: "Open Quitter from anywhere",
                       subtitle: "A keyboard shortcut shows the Quitter panel. Use the suggested one or record your own.")
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show Quitter")
                    Text("Suggested: \(KeyShortcut.defaultShowQuitter.description)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                ShortcutRecorder(action: .showQuitter)
            }
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Label("Shortcuts that quit or hide apps directly stay off until you assign them in Settings → Shortcuts.", systemImage: "info.circle")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PermissionsPage: View {
    var body: some View {
        ScrollView {
            PermissionsOverview()
                .padding(.bottom, 12)
        }
        .scrollIndicators(.automatic)
        .padding(.top, -12)
    }
}

private struct FinishPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let launch = model.launchAtLogin
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: "Automation stays off",
                       subtitle: "Auto Quit can close apps you haven’t used for a while, but only apps you add, and only after you turn it on in the Control Room.")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch Quitter at login")
                        Text("Optional. Keeps Quitter in your menu bar after you restart.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Launch Quitter at login", isOn: Binding(get: { launch.isOn }, set: { launch.setEnabled($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                if let error = launch.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                } else if launch.state == .requiresApproval {
                    Button("Approve in System Settings…") { launch.openLoginItemsSettings() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Label("You can reopen this guide any time from Settings → About or the Help menu.", systemImage: "questionmark.circle")
                .foregroundStyle(.secondary)
        }
        .onAppear { launch.refresh() }
    }
}
