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
        label.lineBreakMode = .byWordWrapping
        label.cell?.wraps = true
        label.cell?.isScrollable = false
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

        // Keep suggestions in the text flow. When the whole completion cannot fit
        // on this line, wrap it at the field edge instead of drawing a separate pill.
        if s.caret != nil {
            let room = limit - anchor.maxX
            let nextLine = room < max(font.pointSize * 1.5, 24)
            let x = nextLine ? (s.field?.minX ?? anchor.minX) + 4 : anchor.maxX - 2
            let width = nextLine
                ? max(24, (s.field?.width ?? screen.maxX - x) - 8)
                : max(24, limit - x)
            let lineHeight = max(line, size.height)
            let firstLineMidY = nextLine ? anchor.midY - lineHeight : anchor.midY
            let textSize = NSAttributedString(string: text, attributes: [.font: font])
                .boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude),
                              options: [.usesLineFragmentOrigin, .usesFontLeading]).size
            let height = max(lineHeight, ceil(textSize.height))
            let f = CGRect(x: x, y: firstLineMidY - height + lineHeight / 2,
                           width: width, height: height)
            pill.isHidden = true
            label.textColor = NSColor(white: 0.55, alpha: 1)
            panel.setFrame(f, display: false)
            label.frame = CGRect(origin: .zero, size: f.size)
            panel.orderFrontRegardless()
            return
        }

        // Without a caret, retain the field-anchored fallback.
        pill.isHidden = false
        label.lineBreakMode = .byTruncatingTail
        label.cell?.wraps = false
        label.textColor = .labelColor
        let w = min(size.width + 16, screen.width - 16), h = size.height + 6
        let x = max(screen.minX + 8, min(anchor.minX, screen.maxX - w - 8))
        var y = anchor.minY - h - 3
        if y < screen.minY { y = anchor.maxY + 3 }
        panel.setFrame(CGRect(x: x, y: y, width: w, height: h), display: false)
        pill.frame = CGRect(x: 0, y: 0, width: w, height: h)
        label.frame = CGRect(x: 6, y: 3, width: w - 12, height: size.height)
        panel.orderFrontRegardless()
    }
}
