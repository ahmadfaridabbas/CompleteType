import AppKit
import Combine

/// User settings, stored in this app's own preferences.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()
    static let defaultOff: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "com.apple.keychainaccess", "com.apple.Passwords", "com.1password.1password", "com.bitwarden.desktop",
        "app.cotypist.Cotypist",
    ]

    private let d = UserDefaults.standard
    @Published var enabled: Bool { didSet { d.set(enabled, forKey: "enabled") } }
    @Published var maxWords: Int { didSet { d.set(maxWords, forKey: "maxWords") } }
    @Published var strictness: Double { didSet { d.set(strictness, forKey: "strictness") } }
    @Published var tabAcceptsAll: Bool { didSet { d.set(tabAcceptsAll, forKey: "tabAcceptsAll") } }
    @Published var showIndicator: Bool { didSet { d.set(showIndicator, forKey: "showIndicator") } }
    @Published var useClipboard: Bool { didSet { d.set(useClipboard, forKey: "useClipboard") } }
    @Published var learn: Bool { didSet { d.set(learn, forKey: "learn") } }
    @Published var checkForUpdates: Bool { didSet { d.set(checkForUpdates, forKey: "checkForUpdates") } }
    @Published var instructions: String { didSet { d.set(instructions, forKey: "instructions") } }
    @Published var modelPath: String { didSet { d.set(modelPath, forKey: "modelPath") } }
    @Published var disabledApps: Set<String> { didSet { d.set(disabledApps.sorted(), forKey: "disabledApps") } }

    private init() {
        d.register(defaults: ["enabled": true, "maxWords": 8, "strictness": 0.4, "showIndicator": true, "checkForUpdates": true])
        enabled = d.bool(forKey: "enabled")
        maxWords = d.integer(forKey: "maxWords")
        strictness = d.double(forKey: "strictness")
        tabAcceptsAll = d.bool(forKey: "tabAcceptsAll")
        showIndicator = d.bool(forKey: "showIndicator")
        useClipboard = d.bool(forKey: "useClipboard")
        learn = d.bool(forKey: "learn")
        checkForUpdates = d.bool(forKey: "checkForUpdates")
        instructions = d.string(forKey: "instructions") ?? ""
        modelPath = d.string(forKey: "modelPath") ?? ""
        disabledApps = d.stringArray(forKey: "disabledApps").map(Set.init) ?? Self.defaultOff
    }

    static var modelsFolder: URL {
        URL.applicationSupportDirectory.appending(path: "CompleteType/Models", directoryHint: .isDirectory)
    }

    var installedModels: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.modelsFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "gguf" }.sorted { $0.path < $1.path }
    }

    /// The chosen model, or the first installed one.
    var activeModel: String? {
        if !modelPath.isEmpty, FileManager.default.fileExists(atPath: modelPath) { return modelPath }
        return installedModels.first?.path
    }
}
