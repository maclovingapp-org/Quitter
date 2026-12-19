import Foundation
import Testing
@testable import QuitterCore

@Suite("Results, shortcuts, and the primary action")
struct SummaryShortcutActionTests {
    @Test func summaryAggregatesOutcomes() {
        let s = ActionSummary(outcomes: [
            (.quit, nil), (.quit, nil), (.forceQuit, nil), (.quit, nil), (.quit, nil),
            (.stillRunning, nil), (.failed, nil),
            (.skipped, .keptOpen),
            (.skipped, .protected),
            (.hidden, nil),
            (.cancelled, nil),
        ])
        #expect(s.closed == 5)
        #expect(s.needsAttention == 2)
        #expect(s.keptOpen == 1)
        #expect(s.skipped == 1)
        #expect(s.hidden == 1)
        #expect(s.cancelled == 1)
        #expect(s.forceQuit == 1)
        #expect(s.phrases == ["5 apps closed", "1 by Force Quit", "1 app hidden", "2 need attention", "1 was kept open", "1 skipped", "1 cancelled"])
        #expect(s.headline == "5 apps closed")
        #expect(!s.isClean)
    }

    @Test func pureForceQuitDoesNotRepeatItself() {
        let s = ActionSummary(outcomes: [(.forceQuit, nil), (.forceQuit, nil)])
        #expect(s.phrases == ["2 apps closed"])
    }

    @Test func summaryPluralization() {
        #expect(ActionSummary(outcomes: [(.quit, nil)]).phrases == ["1 app closed"])
        #expect(ActionSummary(outcomes: [(.stillRunning, nil)]).headline == "1 needs attention")
        #expect(ActionSummary(outcomes: [(.skipped, .keptOpen), (.skipped, .keptOpen)]).phrases == ["2 were kept open"])
        #expect(ActionSummary(outcomes: []).headline == "Nothing to do")
    }

    @Test func activitySessionSummary() {
        let session = ActivitySession(trigger: .automation, action: .quit, entries: [
            ActivityEntry(name: "A", bundleIdentifier: nil, outcome: .quit),
            ActivityEntry(name: "B", bundleIdentifier: nil, outcome: .stillRunning),
        ])
        #expect(session.summary.closed == 1)
        #expect(session.summary.needsAttention == 1)
    }

    @Test func optionTransformsEveryFacetTogether() {
        let normal = PrimaryActionDescriptor.resolve(optionHeld: false)
        let force = PrimaryActionDescriptor.resolve(optionHeld: true)
        #expect(normal.action == .quit)
        #expect(force.action == .forceQuit)
        #expect(normal.title == "Quit Selected")
        #expect(force.title == "Force Quit Selected")
        #expect(normal.systemImage != force.systemImage)
        #expect(normal.help != force.help)
        #expect(normal.accessibilityValue != force.accessibilityValue)
        #expect(!normal.isDestructive && force.isDestructive)
    }

    @Test func forceQuitConfirmationRules() {
        let force = PrimaryActionDescriptor.resolve(optionHeld: true)
        let normal = PrimaryActionDescriptor.resolve(optionHeld: false)
        #expect(force.requiresConfirmation(targetCount: 2, confirmSingleForceQuit: false))
        #expect(!force.requiresConfirmation(targetCount: 1, confirmSingleForceQuit: false))
        #expect(force.requiresConfirmation(targetCount: 1, confirmSingleForceQuit: true))
        #expect(!normal.requiresConfirmation(targetCount: 10, confirmSingleForceQuit: true))
    }

    @Test func shortcutNeedsARealModifier() {
        let plainT = KeyShortcut(keyCode: KeyCodes.t, modifiers: [], keyLabel: "T")
        let shiftT = KeyShortcut(keyCode: KeyCodes.t, modifiers: [.shift], keyLabel: "T")
        #expect(!ShortcutValidator.validate(plainT, for: .showQuitter, assigned: [:]).isAcceptable)
        #expect(!ShortcutValidator.validate(shiftT, for: .showQuitter, assigned: [:]).isAcceptable)
        let f5 = KeyShortcut(keyCode: 96, modifiers: [], keyLabel: "F5")
        #expect(ShortcutValidator.validate(f5, for: .showQuitter, assigned: [:]) == .valid)
        let modifierOnly = KeyShortcut(keyCode: 55, modifiers: [.command], keyLabel: "⌘")
        #expect(!ShortcutValidator.validate(modifierOnly, for: .showQuitter, assigned: [:]).isAcceptable)
    }

    @Test func defaultShortcutIsValid() {
        #expect(ShortcutValidator.validate(.defaultShowQuitter, for: .showQuitter, assigned: [:]) == .valid)
        #expect(ShortcutAction.showQuitter.defaultShortcut == .defaultShowQuitter)
        #expect(ShortcutAction.quitAll.actsImmediately)
        for action in ShortcutAction.allCases where action != .showQuitter {
            #expect(action.defaultShortcut == nil, "destructive shortcuts start unassigned")
        }
        #expect(AppSettings().shortcuts.keys.sorted { $0.rawValue < $1.rawValue } == [.showQuitter])
        #expect(AppSettings().confirmQuitAll, "Quit All asks first by default")
    }

    @Test func destructiveShortcutsNeedTwoModifiers() {
        let cmdK = KeyShortcut(keyCode: 40, modifiers: [.command], keyLabel: "K")
        #expect(ShortcutValidator.validate(cmdK, for: .openControlRoom, assigned: [:]) == .valid)
        #expect(!ShortcutValidator.validate(cmdK, for: .quitSelected, assigned: [:]).isAcceptable)
        let ctrlOptK = KeyShortcut(keyCode: 40, modifiers: [.control, .option], keyLabel: "K")
        #expect(ShortcutValidator.validate(ctrlOptK, for: .quitSelected, assigned: [:]) == .valid)
    }

    @Test func collisionsAreReported() {
        let candidate = KeyShortcut.defaultShowQuitter
        let assigned: [ShortcutAction: KeyShortcut] = [.showQuitter: candidate]
        guard case .conflict = ShortcutValidator.validate(candidate, for: .openControlRoom, assigned: assigned) else {
            Issue.record("expected conflict with another Quitter action"); return
        }
        // Re-recording the same action's own shortcut is fine.
        #expect(ShortcutValidator.validate(candidate, for: .showQuitter, assigned: assigned) == .valid)

        let lock = KeyShortcut(keyCode: KeyCodes.q, modifiers: [.control, .command], keyLabel: "Q")
        guard case .conflict(let message) = ShortcutValidator.validate(lock, for: .showQuitter, assigned: [:]) else {
            Issue.record("expected conflict with Lock Screen"); return
        }
        #expect(message.contains("Lock Screen"))

        let system = [ReservedShortcut(keyCode: 40, modifiers: [.control, .option], owner: "Mission Control")]
        let ctrlOptK = KeyShortcut(keyCode: 40, modifiers: [.control, .option], keyLabel: "K")
        #expect(ShortcutValidator.validate(ctrlOptK, for: .showQuitter, assigned: [:], systemReserved: system) == .conflict("macOS uses ⌃⌥K for Mission Control."))
    }

    @Test func shortcutDisplay() {
        #expect(KeyShortcut.defaultShowQuitter.description == "⌃⌥⌘T")
        #expect(KeyShortcut.defaultShowQuitter.accessibilityLabel == "Control Option Command T")
        let space = KeyShortcut(keyCode: KeyCodes.space, modifiers: [.option], keyLabel: "Space")
        #expect(space.accessibilityLabel == "Option Space")
    }
}
