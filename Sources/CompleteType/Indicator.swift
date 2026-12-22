import AppKit

/// A small black glyph that sits on top of the text's first line, at its left, while the app is active.
@MainActor
final class Indicator {
    enum State { case thinking, ready, nothing }

    static let size: CGFloat = 22
    private static let gap: CGFloat = 6

    private final class IconView: NSView {
        override func draw(_ r: NSRect) { Glyph.drawOutlined(size: bounds.width) }
    }

    private var state: State?
    private var hideLater: DispatchWorkItem?
    private lazy var panel: NSPanel = {
        let frame = CGRect(x: 0, y: 0, width: Self.size, height: Self.size)
        let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .popUpMenu
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.animationBehavior = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.setAccessibilityElement(false)
        p.contentView = IconView(frame: frame)
        return p
    }()

    /// Empty space under the drawn mark inside its square.
    private static let bottomPadding = size * (2.6 - 1.6) / 18

    /// Left of the field, with the glyph's bottom at the top of the text, kept on screen.
    static func origin(textTop: CGFloat?, caret: CGRect?, field: CGRect?, screen: CGRect) -> CGPoint? {
        guard let top = textTop ?? field?.maxY ?? caret?.maxY, let left = field?.minX ?? caret?.minX else { return nil }
        let y = top - bottomPadding
        return CGPoint(x: min(max(left - size - gap, screen.minX + 2), screen.maxX - size),
                       y: min(max(y, screen.minY), screen.maxY - size))
    }

    func show(_ new: State, at s: FieldSnapshot, on screen: CGRect) {
        guard let origin = Self.origin(textTop: s.textTop, caret: s.caret, field: s.field, screen: screen) else { return hide() }
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        if new != state {
            state = new
            // Bright when Tab will accept something, softer otherwise.
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.15
                panel.animator().alphaValue = new == .ready ? 1 : 0.55
            }
        }
        // Leave a moment after typing stops, unless a suggestion is waiting.
        hideLater?.cancel()
        if new == .nothing {
            let work = DispatchWorkItem { [weak self] in self?.hide() }
            hideLater = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
        }
    }

    func hide() {
        hideLater?.cancel()
        panel.orderOut(nil)
        state = nil
    }
}
