import Foundation

/// Modifier keys for a global shortcut. Stored independently of AppKit and Carbon.
public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let control = ShortcutModifiers(rawValue: 1 << 0)
    public static let option = ShortcutModifiers(rawValue: 1 << 1)
    public static let shift = ShortcutModifiers(rawValue: 1 << 2)
    public static let command = ShortcutModifiers(rawValue: 1 << 3)

    /// Symbols in the standard macOS order: ⌃⌥⇧⌘.
    public var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }

    public var spokenNames: [String] {
        var names: [String] = []
        if contains(.control) { names.append("Control") }
        if contains(.option) { names.append("Option") }
        if contains(.shift) { names.append("Shift") }
        if contains(.command) { names.append("Command") }
        return names
    }

    /// Modifiers other than Shift. Shift alone is too easy to hit while typing.
    public var nonShiftCount: Int {
        [ShortcutModifiers.control, .option, .command].filter { contains($0) }.count
    }
}

/// A key plus modifiers. `keyCode` is the hardware virtual key code
/// (the same values as Carbon's `kVK_*` constants).
public struct KeyShortcut: Codable, Hashable, Sendable, CustomStringConvertible {
    public var keyCode: UInt16
    public var modifiers: ShortcutModifiers
    /// The key's label for display, captured from the current keyboard layout
    /// when recorded (for example "T", "Space", "F5").
    public var keyLabel: String

    public init(keyCode: UInt16, modifiers: ShortcutModifiers, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    public var description: String { modifiers.symbols + keyLabel }

    public var accessibilityLabel: String {
        (modifiers.spokenNames + [KeyCodes.spokenName(for: keyCode) ?? keyLabel]).joined(separator: " ")
    }

    public var isFunctionKey: Bool { KeyCodes.functionKeys.contains(keyCode) }

    /// Same physical combination, regardless of the recorded label.
    public func matches(_ other: KeyShortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    /// ⌃⌥⌘T — rarely claimed by apps and far from ⌃⌘Q (Lock Screen).
    public static let defaultShowQuitter = KeyShortcut(keyCode: KeyCodes.t, modifiers: [.control, .option, .command], keyLabel: "T")
}

/// The actions that can have a global shortcut.
public enum ShortcutAction: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case showQuitter
    case quitSelected
    case quitAll
    case hideSelected
    case openControlRoom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .showQuitter: "Show Quitter"
        case .quitSelected: "Quit Selected Apps"
        case .quitAll: "Quit All Apps"
        case .hideSelected: "Hide Selected Apps"
        case .openControlRoom: "Open Control Room"
        }
    }

    public var detail: String {
        switch self {
        case .showQuitter: "Opens the menu-bar panel from anywhere."
        case .quitSelected: "Asks the selected apps — or every app not kept open — to quit. Never force quits."
        case .quitAll: "Asks every app to quit, respecting Keep Open. Never force quits."
        case .hideSelected: "Hides the selected apps, or every visible app when nothing is selected."
        case .openControlRoom: "Brings the Control Room window forward."
        }
    }

    /// Acts on other apps without showing Quitter first.
    public var actsImmediately: Bool {
        self == .quitSelected || self == .quitAll || self == .hideSelected
    }

    public var defaultShortcut: KeyShortcut? {
        self == .showQuitter ? .defaultShowQuitter : nil
    }
}

/// Virtual key codes used by validation and display. Values match Carbon's `kVK_*`.
public enum KeyCodes {
    public static let a: UInt16 = 0
    public static let h: UInt16 = 4
    public static let q: UInt16 = 12
    public static let w: UInt16 = 13
    public static let t: UInt16 = 17
    public static let three: UInt16 = 20
    public static let four: UInt16 = 21
    public static let five: UInt16 = 23
    public static let m: UInt16 = 46
    public static let comma: UInt16 = 43
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let grave: UInt16 = 50
    public static let delete: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let forwardDelete: UInt16 = 117
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126

    /// Modifier-only key codes; a shortcut can never be just one of these.
    public static let modifierKeys: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    public static let functionKeys: Set<UInt16> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, // F1–F12
        105, 107, 113, 106, 64, 79, 80, 90, // F13–F20
    ]

    private static let named: [UInt16: String] = [
        returnKey: "Return", tab: "Tab", space: "Space", delete: "Delete", escape: "Escape",
        forwardDelete: "Forward Delete", leftArrow: "Left Arrow", rightArrow: "Right Arrow",
        downArrow: "Down Arrow", upArrow: "Up Arrow",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    private static let symbols: [UInt16: String] = [
        returnKey: "↩", tab: "⇥", space: "Space", delete: "⌫", escape: "⎋", forwardDelete: "⌦",
        leftArrow: "←", rightArrow: "→", downArrow: "↓", upArrow: "↑",
    ]

    /// Display label for keys whose characters are not printable.
    public static func fixedLabel(for keyCode: UInt16) -> String? {
        symbols[keyCode] ?? (functionKeys.contains(keyCode) ? named[keyCode] : nil)
    }

    public static func spokenName(for keyCode: UInt16) -> String? { named[keyCode] }
}
