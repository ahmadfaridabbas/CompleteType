import CompleteTypeCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var learning = Learning.shared
    @ObservedObject var updater = Updater.shared
    @ObservedObject var controller: Controller
    @ObservedObject var downloader: ModelDownloader
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var confirmErase = false
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 0) {
            form
            Divider()
            VStack(spacing: 2) {
                Text("One word at a time").font(.callout)
                Text("MIT License · © 2026 Ahmad Farid Abbas").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 10)
        }
        .frame(width: 480, height: 660)
    }

    private var form: some View {
        Form {
            Section("Status") {
                LabeledContent(Controller.permissionName) {
                    if controller.trusted { Text("Allowed") } else { Button("Allow…") { controller.askForPermission() } }
                }
                if !controller.trusted {
                    Text(Controller.permissionSteps)
                        .font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("Model") { Text(modelStatus) }
                Text("CompleteType works in apps that expose their text through macOS accessibility. Suggestions appear only at the end of a line. Setup needs app access and a one-time 2.84 GB model download.")
                    .font(.caption).foregroundStyle(.secondary)
                if controller.modelState == .missing || downloader.isBusy { download }
                HStack {
                    Picker("Use", selection: $settings.modelPath) {
                        Text("First installed model").tag("")
                        ForEach(settings.installedModels, id: \.path) { Text($0.lastPathComponent).tag($0.path) }
                        if !settings.modelPath.isEmpty, !settings.installedModels.contains(where: { $0.path == settings.modelPath }) {
                            Text((settings.modelPath as NSString).lastPathComponent).tag(settings.modelPath)
                        }
                    }
                    Button("Choose…", action: chooseModel)
                }
                .onChange(of: settings.modelPath) { controller.reloadModel() }
            }
            Section("Updates") { updates }
            Section("Suggestions") {
                Toggle("Show suggestions", isOn: $settings.enabled)
                Toggle("Show floating icon", isOn: $settings.showIndicator)
                    .onChange(of: settings.showIndicator) { controller.clear() }
                Stepper("Up to \(settings.maxWords) words", value: $settings.maxWords, in: 1...20)
                LabeledContent("Show") {
                    Slider(value: $settings.strictness, in: 0...1) { EmptyView() } minimumValueLabel: { Text("More") } maximumValueLabel: { Text("Surer") }
                }
                Text("Choose whether CompleteType offers more suggestions or waits for a more confident match.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Tab accepts", selection: $settings.tabAcceptsAll) {
                    Text("One word").tag(false)
                    Text("Everything").tag(true)
                }
                Text("Shift-Tab does the other one. Esc dismisses.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Context") {
                TextField("About you", text: $settings.instructions, prompt: Text("Name, role, how you like to write"), axis: .vertical).lineLimit(2...5)
                Toggle("Use copied text as context", isOn: $settings.useClipboard)
            }
            Section("Learning") {
                Toggle("Learn from suggestions I accept", isOn: $settings.learn)
                    .onChange(of: settings.learn) { learning.refreshExamples() }
                Text("Saves accepted suggestions, with up to four words before them, in a file on this Mac. Text with email addresses, links, long codes or four or more digits is skipped. A phrase is used once you have accepted it twice.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Phrases saved") {
                    HStack {
                        Text(learning.count.formatted())
                        Button("Erase…") { confirmErase = true }.disabled(learning.count == 0)
                    }
                }
                if !settings.learn, learning.count > 0 {
                    Text("Learning is off. Saved phrases aren't used, but stay on this Mac until you erase them.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let e = learning.error { Text(e).font(.caption).foregroundStyle(.red) }
            }
            .confirmationDialog("Erase everything CompleteType has learned?", isPresented: $confirmErase) {
                Button("Erase", role: .destructive) { learning.erase() }
            } message: { Text("This can't be undone.") }
            Section("Off in these apps") {
                ForEach(settings.disabledApps.sorted(), id: \.self) { id in
                    HStack {
                        Text(Self.name(id))
                        Spacer()
                        Button("Remove") { settings.disabledApps.remove(id) }
                    }
                }
                Button("Add app…", action: addApp)
            }
            Section {
                Toggle("Open at login", isOn: $atLogin).onChange(of: atLogin) { _, on in
                    do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister(); loginError = nil }
                    catch { loginError = error.localizedDescription }
                }
                LabeledContent("Words completed", value: Stats.total.formatted())
                if let u = Bundle.main.url(forResource: "Licenses", withExtension: "txt") {
                    Button("Licenses") { NSWorkspace.shared.open(u) }
                }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onChange(of: downloader.state) { _, s in if s == .done { controller.reloadModel() } }
    }

    @ViewBuilder private var updates: some View {
        LabeledContent("Version \(updater.version)") {
            switch updater.state {
            case .checking: ProgressView().controlSize(.small)
            case .installing(let r): HStack { ProgressView().controlSize(.small); Text("Installing \(r.version)…") }
            case .available(let r):
                Button(updater.canInstall ? "Update to \(r.version)" : "Get \(r.version)…") { updater.install() }.buttonStyle(.borderedProminent)
            case .latest: HStack { Text("Up to date"); Button("Check Again") { updater.check() } }
            case .idle, .failed: Button("Check for Updates") { updater.check() }
            }
        }
        if updater.available != nil {
            HStack {
                Text(updater.canInstall ? "CompleteType will close and reopen." : "This copy can't update itself. You can download the new version.")
                Spacer()
                Link("What's new", destination: Update.page)
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        if case .failed(let m) = updater.state {
            HStack {
                Text(m).foregroundStyle(.red)
                Spacer()
                Link("Open GitHub", destination: Update.page)
            }
            .font(.caption)
        }
        Toggle("Check for updates once a day", isOn: $settings.checkForUpdates)
    }

    @ViewBuilder private var download: some View {
        switch downloader.state {
        case .downloading(let f):
            HStack {
                ProgressView(value: f) { Text("Downloading \(ModelFile.gemma.title), \(Int(f * 100))%") }
                Button("Stop") { downloader.stop() }
            }
        case .checking, .done:
            HStack { ProgressView().controlSize(.small); Text("Checking the file…") }
        case .idle, .failed:
            VStack(alignment: .leading, spacing: 6) {
                Text("CompleteType needs an AI model, which runs entirely on this Mac.")
                Button("Download \(ModelFile.gemma.title) (2.84 GB)") { downloader.start() }.buttonStyle(.borderedProminent)
                Text("Free, from huggingface.co. Apache 2.0 license.").font(.caption).foregroundStyle(.secondary)
                if case .failed(let m) = downloader.state { Text(m).font(.caption).foregroundStyle(.red) }
            }
        }
    }

    private var modelStatus: String {
        switch controller.modelState {
        case .missing: "No model found"
        case .loading: "Loading…"
        case .ready: "Ready"
        case .failed(let m): m
        }
    }

    static func name(_ id: String) -> String {
        guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return u.deletingPathExtension().lastPathComponent
    }

    private func chooseModel() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "gguf") ?? .data]
        p.directoryURL = Settings.modelsFolder
        if p.runModal() == .OK, let u = p.url { settings.modelPath = u.path }
    }

    private func addApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(filePath: "/Applications")
        if p.runModal() == .OK, let u = p.url, let id = Bundle(url: u)?.bundleIdentifier { settings.disabledApps.insert(id) }
    }
}
