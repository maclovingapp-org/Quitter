import AppKit
import Carbon.HIToolbox
import Observation
import QuitterCore

/// System-wide shortcuts through Carbon's `RegisterEventHotKey`.
///
/// This registers specific key combinations with the window server; Quitter is
/// told only when one of *its* combinations is pressed. It does not observe or
/// record any other keyboard input, and needs no Accessibility permission.
@Observable
final class GlobalShortcutService {
    /// Registration problems by action, such as a combination another app already owns.
    private(set) var registrationErrors: [ShortcutAction: String] = [:]
    private(set) var isSuspended = false

    @ObservationIgnored var onTrigger: ((ShortcutAction) -> Void)?
    @ObservationIgnored private var hotKeys: [ShortcutAction: EventHotKeyRef] = [:]
    @ObservationIgnored private var handlerRef: EventHandlerRef?
    @ObservationIgnored private var current: [ShortcutAction: KeyShortcut] = [:]

    private static let signature: OSType = 0x5154_5452 // 'QTTR'

    func install() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard result == noErr, hotKeyID.signature == GlobalShortcutService.signature else { return OSStatus(eventNotHandledErr) }
            let service = Unmanaged<GlobalShortcutService>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { service.fire(id: hotKeyID.id) }
            return noErr
        }, 1, &spec, context, &handlerRef)
        if status != noErr {
            DiagnosticLog.error("Could not install the shortcut handler (status \(status)).")
        }
    }

    /// Replaces all registrations with `shortcuts`.
    func apply(_ shortcuts: [ShortcutAction: KeyShortcut]) {
        current = shortcuts
        guard !isSuspended else { return }
        register(shortcuts)
    }

    /// Temporarily unregisters everything, so a shortcut recorder can capture any combination.
    func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        unregisterAll()
    }

    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        register(current)
    }

    private func register(_ shortcuts: [ShortcutAction: KeyShortcut]) {
        unregisterAll()
        var errors: [ShortcutAction: String] = [:]
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action] else { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(index + 1))
            let status = RegisterEventHotKey(UInt32(shortcut.keyCode), Self.carbonModifiers(shortcut.modifiers), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                hotKeys[action] = ref
            } else if status == OSStatus(eventHotKeyExistsErr) {
                errors[action] = "Another app is already using \(shortcut). Choose a different shortcut."
            } else {
                errors[action] = "macOS didn’t accept \(shortcut) (error \(status))."
            }
        }
        if errors != registrationErrors { registrationErrors = errors }
        for (action, message) in errors { DiagnosticLog.error("Shortcut for \(action.rawValue): \(message)") }
    }

    private func unregisterAll() {
        for ref in hotKeys.values { UnregisterEventHotKey(ref) }
        hotKeys.removeAll()
    }

    private func fire(id: UInt32) {
        let index = Int(id) - 1
        guard ShortcutAction.allCases.indices.contains(index) else { return }
        onTrigger?(ShortcutAction.allCases[index])
    }

    /// QA: sends a genuine Carbon hot-key event through the installed handler.
    func qaDeliver(index: Int) {
        var event: EventRef?
        guard CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &event) == noErr,
              let event else { return }
        var id = EventHotKeyID(signature: Self.signature, id: UInt32(index + 1))
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }

    static func carbonModifiers(_ modifiers: ShortcutModifiers) -> UInt32 {
        var value = 0
        if modifiers.contains(.command) { value |= cmdKey }
        if modifiers.contains(.option) { value |= optionKey }
        if modifiers.contains(.control) { value |= controlKey }
        if modifiers.contains(.shift) { value |= shiftKey }
        return UInt32(value)
    }

    static func modifiers(fromCarbon value: Int) -> ShortcutModifiers {
        var m: ShortcutModifiers = []
        if value & cmdKey != 0 { m.insert(.command) }
        if value & optionKey != 0 { m.insert(.option) }
        if value & controlKey != 0 { m.insert(.control) }
        if value & shiftKey != 0 { m.insert(.shift) }
        return m
    }

    static func modifiers(from flags: NSEvent.ModifierFlags) -> ShortcutModifiers {
        var m: ShortcutModifiers = []
        if flags.contains(.command) { m.insert(.command) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.control) { m.insert(.control) }
        if flags.contains(.shift) { m.insert(.shift) }
        return m
    }

    /// Shortcuts macOS reports as enabled in Keyboard Shortcuts settings, for collision feedback.
    static func systemReservedShortcuts() -> [ReservedShortcut] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr, let array = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return array.compactMap { entry in
            guard (entry[kHISymbolicHotKeyEnabled as String] as? Bool) ?? false,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let mods = entry[kHISymbolicHotKeyModifiers as String] as? Int,
                  code >= 0, code < 0xFFFF
            else { return nil }
            return ReservedShortcut(keyCode: UInt16(code), modifiers: modifiers(fromCarbon: mods), owner: "a system shortcut in Keyboard settings")
        }
    }
}
