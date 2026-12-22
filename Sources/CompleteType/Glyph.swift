import AppKit

/// The CompleteType mark: a text cursor with an arrow moving forward.
/// Drawn in code, so the menu bar, app icon and floating icon always match.
enum Glyph {
    /// Draws the mark in a square of the given size at the current origin.
    /// `spread` thickens every stroke, which is how the outline is made.
    static func draw(size: CGFloat, cursor: NSColor, arrow: NSColor, spread: CGFloat = 0) {
        let k = size / 18
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * k, y: y * k) }
        func stroke(_ path: NSBezierPath, _ width: CGFloat, _ color: NSColor) {
            path.lineWidth = (width + spread) * k
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
        }
        let x: CGFloat = 5
        let beam = NSBezierPath()
        for (end, inner) in [(CGFloat(15.4), CGFloat(13.8)), (2.6, 4.2)] {
            let mid = end + (inner - end) * 0.4
            beam.move(to: p(x - 2.4, end))
            beam.curve(to: p(x, inner), controlPoint1: p(x - 1, end), controlPoint2: p(x, mid))
            beam.curve(to: p(x + 2.4, end), controlPoint1: p(x, mid), controlPoint2: p(x + 1, end))
        }
        beam.move(to: p(x, 4.2))
        beam.line(to: p(x, 13.8))
        stroke(beam, 1.7, cursor)

        let head = NSBezierPath()
        head.move(to: p(9.2, 9))
        head.line(to: p(15.4, 9))
        head.move(to: p(12.5, 11.9))
        head.line(to: p(15.4, 9))
        head.line(to: p(12.5, 6.1))
        stroke(head, 1.8, arrow)
    }

    /// A black mark with a thin light outline, so it shows on dark windows too.
    static func drawOutlined(size: CGFloat) {
        let light = NSColor(white: 0.92, alpha: 1)
        draw(size: size, cursor: light, arrow: light, spread: 1.5)
        draw(size: size, cursor: .black, arrow: .black)
    }

    /// macOS recolours template images to suit the menu bar.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            draw(size: 18, cursor: .black, arrow: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "CompleteType"
        return image
    }

    static let amber = NSColor(srgbRed: 1, green: 0.78, blue: 0.34, alpha: 1)

    /// The app icon: the mark on a deep green tile.
    static func drawTile(size s: CGFloat, inset: CGFloat) {
        let box = NSRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * inset, dy: s * inset)
        let r = box.width * 0.225
        let tile = NSBezierPath(roundedRect: box, xRadius: r, yRadius: r)
        NSGradient(starting: NSColor(srgbRed: 0.10, green: 0.47, blue: 0.42, alpha: 1),
                   ending: NSColor(srgbRed: 0.03, green: 0.22, blue: 0.22, alpha: 1))!.draw(in: tile, angle: -90)
        let g = box.width * 0.66
        NSGraphicsContext.saveGraphicsState()
        let move = NSAffineTransform()
        // The mark's ink is slightly left of its box's centre.
        move.translateX(by: box.midX - g / 2 + g * 0.012, yBy: box.midY - g / 2)
        move.concat()
        draw(size: g, cursor: .white, arrow: amber)
        NSGraphicsContext.restoreGraphicsState()
    }
}
