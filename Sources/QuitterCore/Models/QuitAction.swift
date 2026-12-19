import Foundation

/// A bulk or per-app action Quitter can request.
public enum QuitAction: String, Codable, Sendable, Hashable, CaseIterable {
    case quit
    case hide
    case forceQuit

    public var title: String {
        switch self {
        case .quit: "Quit"
        case .hide: "Hide"
        case .forceQuit: "Force Quit"
        }
    }

    public var isDestructive: Bool { self == .forceQuit }
}

/// Where an action came from. Recorded in Activity.
public enum ActionTrigger: String, Codable, Sendable, Hashable, CaseIterable {
    case popover
    case controlRoom
    case shortcut
    case menuBarClick
    case automation

    public var title: String {
        switch self {
        case .popover: "Menu bar"
        case .controlRoom: "Control Room"
        case .shortcut: "Shortcut"
        case .menuBarClick: "Menu-bar click"
        case .automation: "Auto Quit"
        }
    }
}

/// Whether an action came from an explicit single-app command or a bulk request.
///
/// Keep Open rules shape *bulk* and *automated* actions. When someone picks
/// "Quit" on one specific row, they are overriding the rule on purpose.
public enum RequestScope: Sendable, Hashable {
    case individual
    case bulk
}

/// Describes the primary control on the action surface. Holding Option turns
/// Quit Selected into Force Quit Selected; every user-visible facet changes together.
public struct PrimaryActionDescriptor: Equatable, Sendable {
    public let action: QuitAction
    public let title: String
    public let systemImage: String
    public let help: String
    public let accessibilityValue: String
    public let isDestructive: Bool

    public static func resolve(optionHeld: Bool) -> PrimaryActionDescriptor {
        if optionHeld {
            return PrimaryActionDescriptor(
                action: .forceQuit,
                title: "Force Quit Selected",
                systemImage: "xmark.octagon.fill",
                help: "Force quit the selected apps right away. Unsaved changes in them will be lost.",
                accessibilityValue: "Force quit. Unsaved changes will be lost.",
                isDestructive: true
            )
        }
        return PrimaryActionDescriptor(
            action: .quit,
            title: "Quit Selected",
            systemImage: "xmark.app.fill",
            help: "Ask the selected apps to quit. Each app can save your work first. Hold Option to force quit.",
            accessibilityValue: "Normal quit. Apps can save your work first.",
            isDestructive: false
        )
    }

    /// Multi-app force quits always confirm; a single-app force quit confirms
    /// only when the person asked for that.
    public func requiresConfirmation(targetCount: Int, confirmSingleForceQuit: Bool) -> Bool {
        guard action == .forceQuit else { return false }
        return targetCount > 1 || (targetCount == 1 && confirmSingleForceQuit)
    }
}
