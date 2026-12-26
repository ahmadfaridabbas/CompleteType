import Foundation

/// Keeps ghost text on the caret's current line instead of moving it below the field.
public enum InlineCompletionLayout {
    public static func frame(caret: CGRect, field: CGRect?, screen: CGRect,
                             lineHeight: CGFloat, minimumWidth: CGFloat) -> CGRect? {
        let x = caret.maxX - 2
        let right = min(screen.maxX, field?.maxX ?? screen.maxX)
        let width = right - x
        guard width >= minimumWidth, lineHeight > 0 else { return nil }
        return CGRect(x: x, y: caret.midY - lineHeight / 2, width: width, height: lineHeight)
    }
}
