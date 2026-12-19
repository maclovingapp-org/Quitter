import SwiftUI

/// The small set of Clear Desk colors. Everything else comes from the system.
enum Theme {
    /// A restrained clear-water blue for ordinary selection and completion.
    static let accent = Color(nsColor: NSColor(name: "QuitterAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.35, green: 0.68, blue: 0.95, alpha: 1)
            : NSColor(srgbRed: 0.10, green: 0.47, blue: 0.80, alpha: 1)
    })

    /// Warnings and Needs Attention.
    static let warning = Color.orange
    /// Force quit and failures only.
    static let destructive = Color.red

    static let rowHeight: CGFloat = 40
    static let popoverWidth: CGFloat = 340
    static let popoverMaxHeight: CGFloat = 540
}
