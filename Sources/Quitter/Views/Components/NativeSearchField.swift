import AppKit
import SwiftUI

/// The system `NSSearchField` for places without a toolbar (the menu-bar
/// panel), where SwiftUI's `.searchable` has no home.
struct NativeSearchField: NSViewRepresentable {
    @Binding var text: String
    var prompt: String
    var focusRequest: Int
    /// Down Arrow or Return moves focus into the list.
    var onMoveToList: () -> Void
    /// Escape with an empty field.
    var onEscapeWhenEmpty: () -> Void

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.focusRingType = .default
        field.controlSize = .regular
        field.setAccessibilityLabel("Search apps")
        field.cell?.setAccessibilityLabel("Search apps")
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.lastFocusRequest != focusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            DispatchQueue.main.async {
                field.window?.makeFirstResponder(field)
                field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: NativeSearchField
        var lastFocusRequest = 0

        init(parent: NativeSearchField) {
            self.parent = parent
            lastFocusRequest = parent.focusRequest
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertNewline(_:)):
                parent.onMoveToList()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                if parent.text.isEmpty {
                    parent.onEscapeWhenEmpty()
                } else {
                    parent.text = ""
                    (control as? NSSearchField)?.stringValue = ""
                }
                return true
            default:
                return false
            }
        }
    }
}
