import XCTest
@testable import CompleteTypeCore

final class PhraseMemoryTests: XCTestCase {
    private func taught(_ times: Int = 2) -> PhraseMemory {
        var m = PhraseMemory()
        for _ in 0..<times { m.learn(before: "Hi Sam,\nThanks, let me circle", accepted: " back after standup.") }
        return m
    }
    func testKeepsOnlyAFewWordsBeforeOnTheSameLine() {
        var m = PhraseMemory()
        m.learn(before: "secret line\none two three four five six", accepted: " seven")
        XCTAssertEqual(m.phrases.map(\.text), ["three four five six seven"])
        m.learn(before: "secret line\nsee you", accepted: " soon")
        XCTAssertEqual(m.phrases.last?.text, "see you soon")
    }
    func testRecallNeedsTwoUses() {
        XCTAssertNil(taught(1).recall(after: "let me circle"))
        XCTAssertEqual(taught().recall(after: "Ok, let me circle"), " back after standup.")
    }
    func testRecallMidWordAnyCaseAndAfterSpace() {
        XCTAssertEqual(taught().recall(after: "Let me circle ba"), "ck after standup.")
        XCTAssertEqual(taught().recall(after: "let me circle "), "back after standup.")
    }
    func testRecallNeedsWholeMatchingWords() {
        XCTAssertNil(taught().recall(after: "circle"))
        XCTAssertNil(taught().recall(after: "outlet me"))
        XCTAssertNil(taught().recall(after: "something else entirely"))
        XCTAssertNil(taught().recall(after: "let me circle back after standup."))
        XCTAssertNil(taught().recall(after: ""))
    }
    func testNoRecallWhenHabitsDisagree() {
        var m = taught()
        for _ in 0..<2 { m.learn(before: "let me circle", accepted: " around the block") }
        XCTAssertNil(m.recall(after: "let me circle"))
    }
    func testSkipsLikelySecrets() {
        var m = PhraseMemory()
        for s in [" is 482913", " is me@example.com", " is https://example.com/x", " is " + String(repeating: "aB", count: 20), ""] {
            XCTAssertFalse(m.learn(before: "code", accepted: s), s)
        }
        XCTAssertEqual(m.count, 0)
    }
    func testForgetsLeastUsedWhenFull() {
        var m = taught()
        for i in 0..<(PhraseMemory.limit + 20) {
            let w = String(i).map { String(UnicodeScalar(97 + $0.wholeNumberValue!)!) }.joined()
            m.learn(before: "a phrase", accepted: " about \(w)", now: Date(timeIntervalSince1970: Double(i)))
        }
        XCTAssertEqual(m.count, PhraseMemory.limit)
        XCTAssertEqual(m.recall(after: "let me circle"), " back after standup.")
    }
    func testSaveLoadAndPrivacyOfFile() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Learned.json")
        XCTAssertEqual(PhraseMemory.load(from: url).count, 0)
        for _ in 0..<2 {
            try taught().save(to: url)
            XCTAssertEqual(PhraseMemory.load(from: url).recall(after: "let me circle"), " back after standup.")
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int, 0o600)
            XCTAssertEqual(try URL(filePath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        }
    }
    func testRecallIsFastWhenFull() {
        var m = PhraseMemory()
        for i in 0..<PhraseMemory.limit {
            let w = String(i).map { String(UnicodeScalar(97 + $0.wholeNumberValue!)!) }.joined()
            m.learn(before: "the longer phrase", accepted: " about \(w) and everything else that follows it here")
        }
        let t = Date()
        for _ in 0..<10 { _ = m.recall(after: "something about the longer phrase about") }
        let ms = Date().timeIntervalSince(t) * 100
        print("recall \(ms) ms (debug build)")
        XCTAssertLessThan(ms, 60)
    }
}
