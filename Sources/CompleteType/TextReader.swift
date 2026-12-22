import AppKit
import ApplicationServices

/// What the focused text field holds at one moment.
struct FieldSnapshot: @unchecked Sendable {
    var before: String
    var after: String
    /// Caret position in AppKit screen coordinates, if the app reports it.
    var caret: CGRect?
    var field: CGRect?
    /// Height of the top of the letters on the first visible line.
    var textTop: CGFloat?
    var font: NSFont?
}

/// Reads the focused text field through macOS Accessibility. Call it off the main thread:
/// a slow app can take a while to answer.
enum TextReader {
    static let maxBefore = 6000

    static func read(pid: pid_t) -> FieldSnapshot? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let el: AXUIElement = element(app, kAXFocusedUIElementAttribute) else {
            // Electron apps only build their accessibility tree when asked.
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            return nil
        }
        AXUIElementSetMessagingTimeout(el, 0.3)

        // Never read password fields.
        if string(el, kAXSubroleAttribute) == (kAXSecureTextFieldSubrole as String) { return nil }
        guard let role = string(el, kAXRoleAttribute) else { return nil }
        let textRoles: Set<String> = [kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String, "AXSearchField"]
        var settable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &settable)
        guard textRoles.contains(role) || settable.boolValue else { return nil }

        guard let sel = range(el, kAXSelectedTextRangeAttribute), sel.length == 0, sel.location > 0 else { return nil }
        let caretAt = sel.location
        // Moves in steps, so the text's start stays put between keystrokes.
        let start = caretAt <= maxBefore ? 0 : (caretAt - maxBefore) / 1000 * 1000 + 1000

        var before = param(el, kAXStringForRangeParameterizedAttribute, CFRange(location: start, length: caretAt - start)) as? String
        var after = ""
        if let total = copy(el, kAXNumberOfCharactersAttribute) as? Int, before != nil {
            let n = min(80, total - caretAt)
            if n > 0 { after = param(el, kAXStringForRangeParameterizedAttribute, CFRange(location: caretAt, length: n)) as? String ?? "" }
        }
        if before == nil || before!.isEmpty {
            guard let value = copy(el, kAXValueAttribute) as? String else { return nil }
            let ns = value as NSString
            guard caretAt <= ns.length else { return nil }
            before = ns.substring(with: NSRange(location: start, length: caretAt - start))
            after = ns.substring(with: NSRange(location: caretAt, length: min(80, ns.length - caretAt)))
        }

        let frame = fieldFrame(el).map(flip)
        return FieldSnapshot(before: before!, after: after, caret: caretRect(el, caretAt),
                             field: frame, textTop: textTop(el, frame), font: font(el, caretAt))
    }

    private static func caretRect(_ el: AXUIElement, _ at: Int) -> CGRect? {
        // The right edge of the previous character is the most widely supported answer.
        if let r = rect(param(el, kAXBoundsForRangeParameterizedAttribute, CFRange(location: at - 1, length: 1))),
           r.height > 4, r.width > 0, r.width < 200 {
            return flip(CGRect(x: r.maxX, y: r.minY, width: 0, height: r.height))
        }
        if let r = rect(param(el, kAXBoundsForRangeParameterizedAttribute, CFRange(location: at, length: 0))), r.height > 4 {
            return flip(CGRect(x: r.minX, y: r.minY, width: 0, height: r.height))
        }
        // Safari and other WebKit views describe the caret with text markers.
        if let marker = copy(el, "AXSelectedTextMarkerRange") {
            var out: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(el, "AXBoundsForTextMarkerRange" as CFString, marker, &out) == .success,
               let r = rect(out), r.height > 4 {
                return flip(CGRect(x: r.maxX, y: r.minY, width: 0, height: r.height))
            }
        }
        return nil
    }

    private static func textTop(_ el: AXUIElement, _ field: CGRect?) -> CGFloat? {
        let first = range(el, kAXVisibleCharacterRangeAttribute)?.location ?? 0
        guard let r = rect(param(el, kAXBoundsForRangeParameterizedAttribute, CFRange(location: max(0, first), length: 1))),
              r.height > 4 else { return nil }
        // A line's box has about a fifth of its height empty above capital letters.
        let top = flip(r).maxY - r.height * 0.2
        guard let field else { return top }
        // When the first line is scrolled away, use the field's own top edge.
        return field.insetBy(dx: 0, dy: -4).minY <= top && top <= field.maxY + 4 ? top : field.maxY
    }

    private static func font(_ el: AXUIElement, _ at: Int) -> NSFont? {
        guard let s = param(el, kAXAttributedStringForRangeParameterizedAttribute, CFRange(location: at - 1, length: 1)) as? NSAttributedString,
              s.length > 0, let info = s.attribute(NSAttributedString.Key("AXFont"), at: 0, effectiveRange: nil) as? [String: Any],
              let size = info["AXFontSize"] as? CGFloat, size > 4 else { return nil }
        if let name = info["AXFontName"] as? String, !name.hasPrefix("."), let f = NSFont(name: name, size: size) { return f }
        return .systemFont(ofSize: size)
    }

    private static func fieldFrame(_ el: AXUIElement) -> CGRect? {
        guard let p = copy(el, kAXPositionAttribute), let s = copy(el, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var o = CGPoint.zero, z = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &o)
        AXValueGetValue(s as! AXValue, .cgSize, &z)
        return CGRect(origin: o, size: z)
    }

    /// Accessibility measures from the top of the main screen, AppKit from the bottom.
    private static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: CGDisplayBounds(CGMainDisplayID()).height - r.maxY, width: r.width, height: r.height)
    }

    private static func copy(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }
    private static func string(_ el: AXUIElement, _ name: String) -> String? { copy(el, name) as? String }
    private static func element(_ el: AXUIElement, _ name: String) -> AXUIElement? {
        guard let v = copy(el, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    private static func range(_ el: AXUIElement, _ name: String) -> CFRange? {
        guard let v = copy(el, name), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CFRange()
        return AXValueGetValue(v as! AXValue, .cfRange, &r) ? r : nil
    }
    private static func param(_ el: AXUIElement, _ name: String, _ r: CFRange) -> CFTypeRef? {
        var r = r, out: CFTypeRef?
        guard let v = AXValueCreate(.cfRange, &r) else { return nil }
        return AXUIElementCopyParameterizedAttributeValue(el, name as CFString, v, &out) == .success ? out : nil
    }
    private static func rect(_ v: CFTypeRef?) -> CGRect? {
        guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        return AXValueGetValue(v as! AXValue, .cgRect, &r) ? r : nil
    }
}
