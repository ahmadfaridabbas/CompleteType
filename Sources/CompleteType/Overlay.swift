import AppKit

/// Draws the suggestion next to the caret. It never takes focus or clicks.
@MainActor
final class Overlay {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private let pill = NSVisualEffectView()

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityElement(false)
        let root = NSView()
        pill.material = .popover
        pill.state = .active
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 5
        pill.autoresizingMask = [.width, .height]
        label.lineBreakMode = .byTruncatingTail
        root.addSubview(pill)
        root.addSubview(label)
        panel.contentView = root
    }

    var isVisible: Bool { panel.isVisible }
    func hide() { panel.orderOut(nil) }

    static func screen(for s: FieldSnapshot) -> CGRect {
        let at = s.caret?.origin ?? s.field?.origin ?? .zero
        return (NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(at) } ?? NSScreen.main)?.frame ?? .zero
    }

    func show(_ text: String, at s: FieldSnapshot) {
        let line = s.caret?.height ?? 18
        let font = s.font ?? .systemFont(ofSize: min(max(line * 0.76, 9), 40))
        label.font = font
        label.stringValue = text
        let size = label.intrinsicContentSize
        let anchor = s.caret ?? s.field.map { CGRect(x: $0.minX + 4, y: $0.minY, width: 0, height: 0) }
        guard let anchor else { return hide() }
        let screen = Self.screen(for: s)
        let limit = min(screen.maxX, s.field?.maxX ?? screen.maxX)

        // Inline when it fits on the line, otherwise a small box just below it.
        let inline = s.caret != nil && anchor.maxX + size.width <= limit + 2
        pill.isHidden = inline
        label.textColor = inline ? NSColor(white: 0.55, alpha: 1) : .labelColor
        if inline {
            let f = CGRect(x: anchor.maxX - 2, y: anchor.midY - size.height / 2, width: size.width + 4, height: size.height)
            panel.setFrame(f, display: false)
            label.frame = CGRect(origin: .zero, size: f.size)
        } else {
            let w = min(size.width + 16, screen.width - 16), h = size.height + 6
            let x = max(screen.minX + 8, min(anchor.minX, screen.maxX - w - 8))
            var y = anchor.minY - h - 3
            if y < screen.minY { y = anchor.maxY + 3 }
            panel.setFrame(CGRect(x: x, y: y, width: w, height: h), display: false)
            pill.frame = CGRect(x: 0, y: 0, width: w, height: h)
            label.frame = CGRect(x: 6, y: 3, width: w - 12, height: size.height)
        }
        panel.orderFrontRegardless()
    }
}
