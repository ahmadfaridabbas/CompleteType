import AppKit

/// Watches key presses, and can swallow the ones used to accept a suggestion.
@MainActor
final class KeyTap {
    /// Marks key events this app creates, so it ignores its own typing.
    static let marker: Int64 = 0x43_54_59_50
    var onKey: ((CGEvent) -> Bool)?
    var onMouse: (() -> Void)?
    private var tap: CFMachPort?

    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, info in
            let this = Unmanaged<KeyTap>.fromOpaque(info!).takeUnretainedValue()
            let swallow = MainActor.assumeIsolated { this.handle(type, event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me) else { return false }
        tap = t
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .keyDown:
            if event.getIntegerValueField(.eventSourceUserData) == Self.marker { return false }
            return onKey?(event) ?? false
        default:
            onMouse?()
            return false
        }
    }

    /// Types text into the focused app.
    static func type(_ text: String) {
        let source = CGEventSource(stateID: .privateState)
        var chunk: [UniChar] = []
        func flush() {
            guard !chunk.isEmpty else { return }
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.flags = []
                e.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                e.setIntegerValueField(.eventSourceUserData, value: marker)
                e.post(tap: .cgSessionEventTap)
            }
            chunk = []
        }
        for ch in text {
            let u = Array(String(ch).utf16)
            if chunk.count + u.count > 18 { flush() }
            chunk += u
        }
        flush()
    }
}
