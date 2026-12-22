import CompleteTypeCore
import Foundation
import os

/// Learns from accepted suggestions, only while the user has turned it on.
@MainActor
final class Learning: ObservableObject {
    static let shared = Learning()
    private static let file = URL.applicationSupportDirectory.appending(path: "CompleteType/Learned.json")

    @Published private(set) var count = 0
    @Published private(set) var error: String?
    /// Kept steady between app switches, because changing them makes the model reread everything.
    private(set) var examples: [String] = []
    private var memory: PhraseMemory
    private var pending: (before: String, accepted: String)?
    private var on: Bool { Settings.shared.learn }

    private init() {
        memory = PhraseMemory.load(from: Self.file)
        count = memory.count
        refreshExamples()
    }

    /// Notes what has been accepted so far. Word-by-word accepts grow into one phrase.
    func accepted(_ text: String, before: String) {
        pending = on ? (before, text) : nil
    }

    /// Stores the phrase once the suggestion is finished with.
    func finish() {
        guard let p = pending else { return }
        pending = nil
        guard on, memory.learn(before: p.before, accepted: p.accepted) else { return }
        count = memory.count
        do { try memory.save(to: Self.file); error = nil } catch { self.error = "Couldn't save: \(error.localizedDescription)" }
        log.notice("learned a phrase, \(self.count, privacy: .public) kept")
    }

    func recall(after text: String) -> String? { on ? memory.recall(after: text) : nil }

    func refreshExamples() { examples = on ? memory.examples() : [] }

    func erase() {
        pending = nil
        do {
            if FileManager.default.fileExists(atPath: Self.file.path) { try FileManager.default.removeItem(at: Self.file) }
            memory = PhraseMemory()
            examples = []
            count = 0
            error = nil
            log.notice("erased learned phrases")
        } catch { self.error = "Couldn't erase: \(error.localizedDescription)" }
    }
}
