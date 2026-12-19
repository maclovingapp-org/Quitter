import AppKit

/// The monochrome menu-bar glyph: a ring with two upright bars, the app icon's
/// motif at menu-bar size. Geometry follows the designer's 106 × 106 SVG. Drawn
/// as a resolution-independent template so macOS tints it like any system extra.
enum MenuBarSymbol {
    static func image(pointSize: CGFloat = 16) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: false) { rect in
            let s = rect.width / 106
            NSColor.black.setStroke()

            let ring = NSBezierPath(ovalIn: NSRect(x: 8 * s, y: 8 * s, width: 90 * s, height: 90 * s))
            ring.lineWidth = 15 * s
            ring.stroke()

            let bars = NSBezierPath()
            for x in [40.5, 65.5] as [CGFloat] {
                bars.move(to: NSPoint(x: x * s, y: 40.5 * s))
                bars.line(to: NSPoint(x: x * s, y: 65.5 * s))
            }
            bars.lineWidth = 13 * s
            bars.lineCapStyle = .round
            bars.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Quitter"
        return image
    }
}
