import Foundation

/// The outcome of checking a proposed global shortcut.
public enum ShortcutValidation: Equatable, Sendable {
    case valid
    /// The combination cannot be used at all.
    case invalid(String)
    /// The combination is already claimed by macOS or another Quitter action.
    case conflict(String)

    public var isAcceptable: Bool { self == .valid }

    public var message: String? {
        switch self {
        case .valid: nil
        case .invalid(let m), .conflict(let m): m
        }
    }
}

/// A shortcut macOS already uses, as reported by the system at runtime.
public struct ReservedShortcut: Sendable, Hashable {
    public var keyCode: UInt16
    public var modifiers: ShortcutModifiers
    public var owner: String

    public init(keyCode: UInt16, modifiers: ShortcutModifiers, owner: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.owner = owner
    }
}

public enum ShortcutValidator {
    /// Combinations every Mac relies on. Checked in addition to whatever the
    /// system reports as its current symbolic hot keys.
    public static let wellKnown: [ReservedShortcut] = [
        ReservedShortcut(keyCode: KeyCodes.q, modifiers: [.command], owner: "Quit in every app"),
        ReservedShortcut(keyCode: KeyCodes.w, modifiers: [.command], owner: "Close Window in every app"),
        ReservedShortcut(keyCode: KeyCodes.h, modifiers: [.command], owner: "Hide in every app"),
        ReservedShortcut(keyCode: KeyCodes.m, modifiers: [.command], owner: "Minimize in every app"),
        ReservedShortcut(keyCode: KeyCodes.a, modifiers: [.command], owner: "Select All in every app"),
        ReservedShortcut(keyCode: KeyCodes.comma, modifiers: [.command], owner: "Settings in every app"),
        ReservedShortcut(keyCode: KeyCodes.tab, modifiers: [.command], owner: "the app switcher"),
        ReservedShortcut(keyCode: KeyCodes.tab, modifiers: [.command, .shift], owner: "the app switcher"),
        ReservedShortcut(keyCode: KeyCodes.grave, modifiers: [.command], owner: "Cycle Windows"),
        ReservedShortcut(keyCode: KeyCodes.space, modifiers: [.command], owner: "Spotlight"),
        ReservedShortcut(keyCode: KeyCodes.q, modifiers: [.control, .command], owner: "Lock Screen"),
        ReservedShortcut(keyCode: KeyCodes.q, modifiers: [.shift, .command], owner: "Log Out"),
        ReservedShortcut(keyCode: KeyCodes.escape, modifiers: [.option, .command], owner: "Force Quit Applications"),
        ReservedShortcut(keyCode: KeyCodes.three, modifiers: [.shift, .command], owner: "Screenshot"),
        ReservedShortcut(keyCode: KeyCodes.four, modifiers: [.shift, .command], owner: "Screenshot"),
        ReservedShortcut(keyCode: KeyCodes.five, modifiers: [.shift, .command], owner: "Screenshot"),
    ]

    /// Validates `candidate` for `action`.
    ///
    /// - Parameters:
    ///   - assigned: current Quitter assignments; the action being edited is ignored.
    ///   - systemReserved: shortcuts macOS reports as enabled right now.
    public static func validate(
        _ candidate: KeyShortcut,
        for action: ShortcutAction,
        assigned: [ShortcutAction: KeyShortcut],
        systemReserved: [ReservedShortcut] = []
    ) -> ShortcutValidation {
        if KeyCodes.modifierKeys.contains(candidate.keyCode) {
            return .invalid("Add a regular key to the modifiers.")
        }
        if candidate.modifiers.nonShiftCount == 0 && !candidate.isFunctionKey {
            return .invalid("Include Command, Option, or Control so ordinary typing can’t trigger it.")
        }
        if candidate.keyCode == KeyCodes.escape && candidate.modifiers.isEmpty {
            return .invalid("Escape on its own is reserved for cancelling.")
        }
        if action.actsImmediately && candidate.modifiers.nonShiftCount < 2 {
            return .invalid("Shortcuts that act on other apps need at least two of Command, Option, and Control.")
        }
        for (other, shortcut) in assigned where other != action && shortcut.matches(candidate) {
            return .conflict("Already used for “\(other.title)”.")
        }
        for reserved in wellKnown + systemReserved
        where reserved.keyCode == candidate.keyCode && reserved.modifiers == candidate.modifiers {
            return .conflict("macOS uses \(candidate) for \(reserved.owner).")
        }
        return .valid
    }
}
