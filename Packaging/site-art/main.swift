// Draws the website's icons and social card from the app's own mark.
// Built with Glyph.swift by `make site-art`. Usage: site-art docs/assets
import AppKit
let dir = CommandLine.arguments[1]
func png(_ w: Int, _ h: Int, _ name: String, _ draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name)"))
}
for (px, name) in [(16, "favicon-16.png"), (32, "favicon-32.png"), (192, "icon-192.png"), (512, "icon-512.png")] {
    png(px, px, name) { Glyph.drawTile(size: CGFloat(px), inset: 0.02) }
}
png(180, 180, "apple-touch-icon.png") {
    NSColor(srgbRed: 0.03, green: 0.22, blue: 0.22, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 180, height: 180).fill()
    Glyph.drawTile(size: 180, inset: 0)
}
png(1200, 630, "og-image.png") {
    NSColor(srgbRed: 0.05, green: 0.08, blue: 0.075, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: 1200, height: 630).fill()
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState(); ctx.translateBy(x: 80, y: 430); Glyph.drawTile(size: 120, inset: 0); ctx.restoreGState()
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: NSFont, _ c: NSColor) -> CGFloat {
        let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c])
        a.draw(at: NSPoint(x: x, y: y)); return x + a.size().width
    }
    let ink = NSColor(white: 0.96, alpha: 1), soft = NSColor(white: 0.62, alpha: 1)
    _ = text("CompleteType", 228, 462, .systemFont(ofSize: 44, weight: .semibold), ink)
    _ = text("Finish your sentences,", 78, 280, .systemFont(ofSize: 80, weight: .semibold), ink)
    let serif = NSFont(name: "NewYork-RegularItalic", size: 84) ?? NSFont(name: "Georgia-Italic", size: 80)!
    _ = text("one word at a time.", 78, 180, serif, Glyph.amber)
    _ = text("Private autocomplete for Mac. Free, open source, runs offline.", 80, 82, .systemFont(ofSize: 30), soft)
}
