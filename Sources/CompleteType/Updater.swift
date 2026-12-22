import AppKit
import CompleteTypeCore
import os

/// Looks for new versions once a day and installs one when the user asks.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable { case idle, checking, latest, available(Release), installing(Release), failed(String) }

    static let shared = Updater()
    @Published private(set) var state = State.idle
    private var timer: Timer?
    private let d = UserDefaults.standard

    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    /// Who must have signed an update. Empty in copies built without a release certificate.
    private var requirement: String { Bundle.main.object(forInfoDictionaryKey: "CTUpdateRequirement") as? String ?? "" }
    /// Without this the app can only point to the download page.
    var canInstall: Bool { !requirement.isEmpty && Update.canReplace(Bundle.main.bundleURL) }
    var available: Release? { if case .available(let r) = state { r } else { nil } }
    var isBusy: Bool { switch state { case .checking, .installing: true; default: false } }

    func start() {
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
    }

    private func checkIfDue() {
        let last = d.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        // A last check in the future means the clock was changed.
        if Settings.shared.checkForUpdates, abs(last.timeIntervalSinceNow) > 86_400 { check(quietly: true) }
    }

    func check(quietly: Bool = false) {
        guard !isBusy else { return }
        let before = state
        state = .checking
        Task {
            do {
                var r = URLRequest(url: Update.page, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                r.httpMethod = "HEAD"
                let (_, response) = try await Self.session.data(for: r)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.server }
                let release = try Update.parse(latestPage: response.url, current: version)
                d.set(Date(), forKey: "lastUpdateCheck")
                state = release.map(State.available) ?? .latest
                log.notice("update check: \(release?.version ?? "up to date", privacy: .public)")
            } catch {
                log.notice("update check failed")
                state = quietly ? before : .failed(error.localizedDescription)
            }
        }
    }

    func install() {
        guard case .available(let release) = state else { return }
        guard canInstall else { NSWorkspace.shared.open(Update.page); return }
        state = .installing(release)
        let app = Bundle.main.bundleURL, requirement = requirement
        Task {
            do {
                let (file, response) = try await Self.session.download(from: release.archive)
                defer { try? FileManager.default.removeItem(at: file) }
                let status = (response as? HTTPURLResponse)?.statusCode
                guard status == 200 else { throw status == 404 ? UpdateError.noArchive : .server }
                try await Task.detached {
                    try Update.install(archive: file, version: release.version, over: app, requirement: requirement)
                }.value
                log.notice("installed update \(release.version, privacy: .public)")
                do { try Self.reopenAfterQuit(app) } catch {
                    state = .failed("Version \(release.version) is installed. Quit and reopen CompleteType to use it.")
                    return
                }
                NSApp.terminate(nil)
            } catch {
                log.notice("update failed: \(error.localizedDescription, privacy: .public)")
                state = .failed(error.localizedDescription)
            }
        }
    }

    private static let session = URLSession(configuration: .ephemeral)

    /// Leaves a small helper behind that opens the new version once this one has quit.
    private static func reopenAfterQuit(_ app: URL) throws {
        let p = Process()
        p.executableURL = URL(filePath: "/bin/sh")
        // The path is passed as an argument, never as part of the script.
        p.arguments = ["-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open "$2""#, "sh",
                       String(ProcessInfo.processInfo.processIdentifier), app.path]
        try p.run()
    }
}
