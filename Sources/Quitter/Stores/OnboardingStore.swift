import Foundation
import Observation

/// Page state for the first-run guide. Completion itself is persisted in settings.
@Observable
final class OnboardingStore {
    enum Page: Int, CaseIterable {
        case welcome, clickBehavior, shortcut, permissions, automation

        var title: String {
            switch self {
            case .welcome: "Welcome"
            case .clickBehavior: "Menu Bar"
            case .shortcut: "Shortcut"
            case .permissions: "Permissions"
            case .automation: "Finish"
            }
        }
    }

    var page: Page = .welcome

    var isFirst: Bool { page == .welcome }
    var isLast: Bool { page == .automation }

    func next() {
        if let next = Page(rawValue: page.rawValue + 1) { page = next }
    }

    func back() {
        if let prev = Page(rawValue: page.rawValue - 1) { page = prev }
    }

    func restart() { page = .welcome }
}
