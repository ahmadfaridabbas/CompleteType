// Writes the app icon. Built with Glyph.swift by the Makefile. Usage: make-icon out.iconset
import AppKit
let dir = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // Small sizes use more of the canvas, so the mark stays readable.
        Glyph.drawTile(size: CGFloat(px), inset: px <= 32 ? 0.04 : 0.098)
        try! rep.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: "\(dir)/icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"))
    }
}
