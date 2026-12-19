import MaclovingKit
import SwiftUI

extension AppModel {
    /// Created once, before any scene, and shared by the delegate and scenes.
    static let shared = AppModel()
}

@main
struct QuitterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared

    var body: some Scene {
        // The Control Room: Quitter's primary management window. One instance;
        // opening it again brings the existing window forward.
        Window("Quitter", id: WindowRouter.SceneID.controlRoom) {
            ControlRoomView()
                .environment(model)
                .capturesWindowActions(model.windows)
                .qaEnvironment()
                .resolvesMotion(appPreference: model.settings.settings.reduceMotion)
        }
        .defaultSize(width: 860, height: 600)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .commands {
            QuitterCommands(model: model)
            MaclovingCommands(macloving: model.macloving)
        }

        Window("Welcome to Quitter", id: WindowRouter.SceneID.onboarding) {
            OnboardingView()
                .environment(model)
                .capturesWindowActions(model.windows)
                .qaEnvironment()
                .resolvesMotion(appPreference: model.settings.settings.reduceMotion)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(model.settings.settings.needsOnboarding ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .defaultPosition(.center)

        Settings {
            SettingsView()
                .environment(model)
                .capturesWindowActions(model.windows)
                .qaEnvironment()
                .resolvesMotion(appPreference: model.settings.settings.reduceMotion)
        }
    }
}
