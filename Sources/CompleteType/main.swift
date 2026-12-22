import AppKit
import os
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = Controller()
    private let settings = Settings.shared
    private var item: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Glyph.menuBarImage()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        installEditMenu()
        controller.start()
        Updater.shared.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let item = self?.item else { return }
            let w = item.button?.window
            let shown = w?.occlusionState.contains(.visible) ?? false
            log.notice("menu bar icon: allowed \(item.isVisible, privacy: .public), on screen \(shown, privacy: .public), frame \(w?.frame.debugDescription ?? "none", privacy: .public), image \(item.button?.image?.size.debugDescription ?? "none", privacy: .public)")
        }
        if !controller.trusted || settings.activeModel == nil { openSettings() }
    }

    func applicationWillTerminate(_ n: Notification) { controller.shutdown() }

    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return true }

    /// Without this, copy and paste do not work in the settings window.
    private func installEditMenu() {
        let main = NSMenu(), holder = NSMenuItem(), edit = NSMenu(title: "Edit")
        for (t, s, k) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                          ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a"),
                          ("Close", #selector(NSWindow.performClose(_:)), "w")] {
            edit.addItem(withTitle: t, action: s, keyEquivalent: k)
        }
        holder.submenu = edit
        main.addItem(holder)
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let total = Stats.total, today = Stats.today
        let words = NSMenuItem(title: "\(total.formatted()) \(total == 1 ? "word" : "words") completed", action: nil, keyEquivalent: "")
        if #available(macOS 14.4, *) { words.subtitle = "\(today.formatted()) today" }
        menu.addItem(words)
        menu.addItem(.separator())
        func add(_ title: String, _ action: Selector?, on: Bool = false, key: String = "") {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            i.state = on ? .on : .off
            menu.addItem(i)
        }
        if !controller.trusted { add("Allow Access to Apps…", #selector(allow)) }
        switch controller.modelState {
        case .missing: add("Download Model…", #selector(openSettings))
        case .loading: add("Loading model…", nil)
        case .failed: add("Model failed to load", nil)
        case .ready: break
        }
        add("Show Suggestions", #selector(toggle), on: settings.enabled)
        if let app = controller.frontApp, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier {
            add("Suggest in \(app.localizedName ?? id)", #selector(toggleApp), on: !settings.disabledApps.contains(id))
        }
        menu.addItem(.separator())
        if let r = Updater.shared.available { add("Update to \(r.version)…", #selector(openSettings)) }
        else { add("Check for Updates…", #selector(checkForUpdates)) }
        add("Settings…", #selector(openSettings), key: ",")
        add("Quit CompleteType", #selector(quit), key: "q")
    }

    @objc private func allow() { controller.askForPermission() }
    @objc private func toggle() { settings.enabled.toggle(); controller.clear() }
    @objc private func toggleApp() {
        guard let id = controller.frontApp?.bundleIdentifier else { return }
        if settings.disabledApps.remove(id) == nil { settings.disabledApps.insert(id) }
        controller.clear()
    }
    @objc private func checkForUpdates() { Updater.shared.check(); openSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func openSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller, downloader: controller.downloader)))
            w.title = "CompleteType Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
