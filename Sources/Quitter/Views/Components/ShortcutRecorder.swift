import AppKit
import SwiftUI
import QuitterCore

/// Records a global shortcut. Keyboard operable: press the control (Space or
/// Return), type the combination, Escape cancels, Delete clears.
///
/// While recording it listens only to key events sent to Quitter's own
/// window, and all global shortcuts are paused so any combination can be captured.
struct ShortcutRecorder: View {
    @Environment(AppModel.self) private var model
    let action: ShortcutAction

    @State private var isRecording = false
    @State private var liveModifiers: ShortcutModifiers = []
    @State private var feedback: ShortcutValidation?
    @State private var monitor: Any?

    private var shortcut: KeyShortcut? { model.settings.shortcut(for: action) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: toggleRecording) {
                    Text(displayText)
                        .monospacedDigit()
                        .frame(minWidth: 120)
                        .foregroundStyle(isRecording ? Theme.accent : (shortcut == nil ? .secondary : .primary))
                }
                .buttonStyle(.bordered)
                .help(isRecording ? "Type the new shortcut. Escape cancels; Delete clears." : "Click to record a shortcut for \(action.title).")
                .accessibilityLabel("\(action.title) shortcut")
                .accessibilityValue(isRecording ? "Recording. Type the new shortcut, or press Escape to cancel." : (shortcut?.accessibilityLabel ?? "None"))
                .accessibilityHint("Activate to record a new shortcut.")

                if shortcut != nil && !isRecording {
                    Button {
                        model.settings.setShortcut(nil, for: action)
                        feedback = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Clear this shortcut")
                    .accessibilityLabel("Clear \(action.title) shortcut")
                }

                if let fallback = action.defaultShortcut, shortcut.map({ !$0.matches(fallback) }) ?? true, !isRecording {
                    Button("Reset") {
                        model.settings.setShortcut(fallback, for: action)
                        feedback = nil
                    }
                    .buttonStyle(.borderless)
                    .help("Restore \(fallback.description)")
                    .accessibilityLabel("Reset \(action.title) shortcut to \(fallback.accessibilityLabel)")
                }
            }

            if let message = feedback?.message ?? model.shortcuts.registrationErrors[action] {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .trailing)
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var displayText: String {
        if isRecording { return liveModifiers.isEmpty ? "Type Shortcut…" : liveModifiers.symbols + "…" }
        return shortcut?.description ?? "Record Shortcut"
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        feedback = nil
        isRecording = true
        liveModifiers = []
        model.shortcuts.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            handle(event)
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        liveModifiers = []
        model.shortcuts.resume()
    }

    /// Returns nil to consume the event while recording.
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard isRecording else { return event }
        let modifiers = GlobalShortcutService.modifiers(from: event.modifierFlags.intersection(.deviceIndependentFlagsMask))
        if event.type == .flagsChanged {
            liveModifiers = modifiers
            return nil
        }
        let keyCode = UInt16(event.keyCode)
        if keyCode == KeyCodes.escape && modifiers.isEmpty {
            stopRecording()
            return nil
        }
        if (keyCode == KeyCodes.delete || keyCode == KeyCodes.forwardDelete) && modifiers.isEmpty {
            model.settings.setShortcut(nil, for: action)
            stopRecording()
            return nil
        }
        let label = KeyCodes.fixedLabel(for: keyCode)
            ?? event.charactersIgnoringModifiers?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? "Key \(keyCode)"
        let candidate = KeyShortcut(keyCode: keyCode, modifiers: modifiers, keyLabel: label)
        let result = ShortcutValidator.validate(
            candidate,
            for: action,
            assigned: model.settings.settings.shortcuts,
            systemReserved: GlobalShortcutService.systemReservedShortcuts()
        )
        if result.isAcceptable {
            model.settings.setShortcut(candidate, for: action)
            feedback = nil
            stopRecording()
        } else {
            feedback = result
            liveModifiers = []
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: result.message ?? "", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
        return nil
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
