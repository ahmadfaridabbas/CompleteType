import AppKit
import Carbon.HIToolbox
import CompleteTypeCore
import os

/// Records what happened, never what was typed.
let log = Logger(subsystem: "com.completetype.CompleteType", category: "activity")

/// Connects key presses, the focused text field, the model and the overlay.
@MainActor
final class Controller: ObservableObject {
    enum ModelState: Equatable { case missing, loading, ready, failed(String) }

    @Published private(set) var modelState = ModelState.missing
    @Published private(set) var trusted = Controller.hasAccess(prompt: false)
    let downloader = ModelDownloader(file: .gemma, folder: Settings.modelsFolder)
    private let settings = Settings.shared
    private let learning = Learning.shared
    private let engine = Engine()
    private let tap = KeyTap()
    private let overlay = Overlay()
    private let indicator = Indicator()
    private let reader = DispatchQueue(label: "CompleteType.reader", qos: .userInteractive)

    private var suggestion: (anchor: String, text: String)?
    /// What is still on offer after any part already typed.
    private var remaining = ""
    /// Rises on every change, so late answers can be recognised and dropped.
    private var generation = 0
    private var loadedPath: String?
    private var timer: Timer?

    func start() {
        tap.onKey = { [weak self] in self?.key($0) ?? false }
        tap.onMouse = { [weak self] in self?.clear() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.clear(); self?.learning.refreshExamples() }
        }
        reloadModel()
        log.notice("started, accessibility \(self.trusted, privacy: .public)")
        checkPermission()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermission() }
        }
    }

    private func checkPermission() {
        let now = Self.hasAccess(prompt: false)
        if now != trusted { trusted = now }
        guard now else { return }
        let ok = tap.start()
        log.notice("accessibility allowed, key access \(ok, privacy: .public)")
        if ok { timer?.invalidate(); timer = nil }
    }

    /// Since macOS 27.3 people can allow access to only some apps. Suggestions and
    /// the Tab key need all of them, so ask for exactly that.
    private static func hasAccess(prompt: Bool) -> Bool {
        var options: [String: Any] = ["AXTrustedCheckOptionPrompt": prompt]
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = kAXTrustedCheckTargetAllApplications as String
        }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// What System Settings calls this permission on the running macOS version.
    static var permissionName: String {
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }

    static var permissionSteps: String {
        if #available(macOS 27.3, *) {
            return """
            1. In System Settings, click + under \(permissionName).
            2. Under Recently Requested, choose CompleteType.
            3. Choose Override System Protections, then confirm. Choosing only some apps is not enough.
            This is broad access: it lets CompleteType read text fields and type in every app.
            """
        }
        return "Turn on CompleteType in the list that opens. If it is already on, remove it with the minus button and add it again."
    }

    func askForPermission() {
        // macOS may show its own prompt only once, so open the settings page as well.
        _ = Self.hasAccess(prompt: true)
        let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        log.notice("access: any app \(AXIsProcessTrusted(), privacy: .public), all apps \(Self.hasAccess(prompt: false), privacy: .public)")
        log.notice("opened accessibility settings \(NSWorkspace.shared.open(page), privacy: .public)")
    }

    func reloadModel() {
        guard let path = settings.activeModel else { modelState = .missing; return }
        guard path != loadedPath else { return }
        clear()
        loadedPath = path
        modelState = .loading
        engine.load(path: path) { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.loadedPath == path else { return }
                if let error { self.loadedPath = nil; self.modelState = .failed(error.localizedDescription) }
                else { self.modelState = .ready }
                log.notice("model loaded \(error == nil, privacy: .public)")
            }
        }
    }

    func shutdown() { clear(); engine.shutdown() }

    var frontApp: NSRunningApplication? { NSWorkspace.shared.frontmostApplication }

    func clear() {
        learning.finish()
        generation += 1
        suggestion = nil
        remaining = ""
        overlay.hide()
        indicator.hide()
        engine.cancel()
    }

    private func present(_ text: String, at s: FieldSnapshot) {
        overlay.show(text, at: s)
        indicate(.ready, at: s)
    }

    private func indicate(_ state: Indicator.State, at s: FieldSnapshot) {
        guard settings.showIndicator else { return }
        indicator.show(state, at: s, on: Overlay.screen(for: s))
    }

    // MARK: Keys

    /// Returns true when the key was used here and should not reach the app.
    private func key(_ e: CGEvent) -> Bool {
        let code = Int(e.getIntegerValueField(.keyboardEventKeycode))
        let flags = e.flags
        let command = !flags.intersection([.maskCommand, .maskControl]).isEmpty

        if overlay.isVisible, !remaining.isEmpty, !command, !flags.contains(.maskAlternate) {
            if code == kVK_Tab {
                accept(all: settings.tabAcceptsAll != flags.contains(.maskShift))
                return true
            }
            if code == kVK_Escape { log.notice("dismissed"); clear(); return true }
        }
        let moves = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End,
                     kVK_PageUp, kVK_PageDown, kVK_Escape, kVK_Tab, kVK_Return, kVK_ANSI_KeypadEnter]
        if command || moves.contains(code) { clear(); return false }

        // Typing along with the suggestion keeps it; anything else removes it at once.
        var n = 0
        var chars = [UniChar](repeating: 0, count: 8)
        e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &n, unicodeString: &chars)
        let typed = String(utf16CodeUnits: chars, count: n)
        if typed.isEmpty || !remaining.hasPrefix(typed) { overlay.hide() }
        refresh(after: 0.035)
        return false
    }

    private func accept(all: Bool) {
        let part = all ? remaining : TextLogic.nextWord(remaining)
        remaining = String(remaining.dropFirst(part.count))
        if let s = suggestion { learning.accepted(String(s.text.dropLast(remaining.count)), before: s.anchor) }
        log.notice("accepted \(all ? "all" : "one word", privacy: .public)")
        overlay.hide()
        KeyTap.type(part)
        Stats.add(part)
        refresh(after: 0.07)
    }

    // MARK: Suggesting

    private func refresh(after delay: TimeInterval) {
        generation += 1
        engine.cancel()
        let mine = generation
        guard settings.enabled, modelState == .ready, !IsSecureEventInputEnabled(),
              let app = frontApp, !settings.disabledApps.contains(app.bundleIdentifier ?? "") else { return clear() }
        let pid = app.processIdentifier
        reader.asyncAfter(deadline: .now() + delay) { [weak self] in
            let snapshot = TextReader.read(pid: pid)
            DispatchQueue.main.async {
                guard let self, self.generation == mine else { return }
                self.handle(snapshot, mine)
            }
        }
    }

    private func handle(_ s: FieldSnapshot?, _ mine: Int) {
        // Only at the end of a line, so suggestions never cover existing text.
        guard let s else { log.notice("no readable text field"); return clear() }
        guard s.before.filter({ !$0.isWhitespace }).count >= 3,
              s.after.prefix(while: { !$0.isNewline }).allSatisfy(\.isWhitespace) else { return clear() }

        if let old = suggestion,
           let left = TextLogic.remainder(anchor: old.anchor, suggestion: old.text, now: s.before), !left.isEmpty {
            remaining = left
            present(left, at: s)
            return
        }
        learning.finish()
        suggestion = nil
        remaining = ""
        overlay.hide()
        if let known = learning.recall(after: s.before) {
            let text = TextLogic.trim(known, maxWords: settings.maxWords, complete: true)
            if !text.isEmpty {
                suggestion = (s.before, text)
                remaining = text
                present(text, at: s)
                log.notice("suggested \(text.count, privacy: .public) characters from learning")
                return
            }
        }
        indicate(.thinking, at: s)

        var r = CompletionRequest(text: s.before)
        r.maxWords = settings.maxWords
        r.strictness = settings.strictness
        r.instructions = settings.instructions
        r.examples = learning.examples
        if settings.useClipboard { r.clipboard = Self.clipboardText() }
        let began = Date()
        engine.complete(r) { [weak self] text in
            DispatchQueue.main.async {
                guard let self, self.generation == mine else { return }
                let ms = Int(Date().timeIntervalSince(began) * 1000)
                guard let text else {
                    self.indicate(.nothing, at: s)
                    log.notice("no confident suggestion, \(ms, privacy: .public) ms")
                    return
                }
                self.suggestion = (s.before, text)
                self.remaining = text
                self.present(text, at: s)
                log.notice("suggested \(text.count, privacy: .public) characters in \(ms, privacy: .public) ms, caret \(s.caret != nil, privacy: .public), shown \(self.overlay.isVisible, privacy: .public), text top \(s.textTop ?? -1, privacy: .public), field \(s.field?.debugDescription ?? "none", privacy: .public)")
            }
        }
    }

    /// Copied text, except anything a password manager marked as private.
    private static func clipboardText() -> String {
        let p = NSPasteboard.general
        let hidden = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"].map { NSPasteboard.PasteboardType($0) }
        if let types = p.types, types.contains(where: hidden.contains) { return "" }
        return String((p.string(forType: .string) ?? "").prefix(800))
    }
}
