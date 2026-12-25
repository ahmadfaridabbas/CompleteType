import XCTest
@testable import CompleteTypeCore

final class TextLogicTests: XCTestCase {
    func testHealingSplit() {
        XCTAssertTrue(TextLogic.splitForHealing("I want to g") == ("I want to", " g"))
        XCTAssertTrue(TextLogic.splitForHealing("I want to ") == ("I want to", " "))
        XCTAssertTrue(TextLogic.splitForHealing("a\nb") == ("a\n", "b"))
        XCTAssertTrue(TextLogic.splitForHealing("a\n") == ("a\n", ""))
        XCTAssertTrue(TextLogic.splitForHealing("hi") == ("", "hi"))
        XCTAssertTrue(TextLogic.splitForHealing("") == ("", ""))
    }
    func testNextWord() {
        XCTAssertEqual(TextLogic.nextWord(" able to"), " able")
        XCTAssertEqual(TextLogic.nextWord("nd the"), "nd")
        XCTAssertEqual(TextLogic.nextWord(""), "")
    }
    func testRemainder() {
        XCTAssertEqual(TextLogic.remainder(anchor: "I am", suggestion: " going home", now: "I am go"), "ing home")
        XCTAssertEqual(TextLogic.remainder(anchor: "I am", suggestion: " going", now: "I am going"), "")
        XCTAssertNil(TextLogic.remainder(anchor: "I am", suggestion: " going", now: "I am x"))
        XCTAssertNil(TextLogic.remainder(anchor: "I am", suggestion: " going", now: "I a"))
    }
    func testRemainderInLongTextWhoseStartMoved() {
        let a = (0..<200).map { "w\($0)" }.joined(separator: " ")
        XCTAssertEqual(TextLogic.remainder(anchor: a, suggestion: " going home", now: String(a.dropFirst(300)) + " going"), " home")
        XCTAssertNil(TextLogic.remainder(anchor: a, suggestion: " going home", now: a + " x"))
    }
    func testWordCount() {
        XCTAssertEqual(TextLogic.wordCount(" able to attend."), 3)
        XCTAssertEqual(TextLogic.wordCount("tions."), 1)
        XCTAssertEqual(TextLogic.wordCount("  "), 0)
    }
    func testStopsRepeatedSingleWord() {
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern(" yourself yourself yourself"), " yourself")
    }
    func testStopsRepeatedPhrase() {
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern("ticated and sophisticated and sophisticated and"), "ticated and sophisticated")
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern("I look forward to hearing from you"), "I look forward to hearing from you")
    }
    func testStopsRepeatedCharacterRun() {
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern(" opqrstmnopqrstmnopqrstmnopqrst"), " opqrstmn")
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern(" mnmnmnmnmnmn"), " mn")
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern(" mnmn"), " mnmn")
        XCTAssertEqual(TextLogic.stopBeforeRepeatedPattern(" banana cabana"), " banana cabana")
    }
    func testTrim() {
        XCTAssertEqual(TextLogic.trim(" one two thr", maxWords: 8, complete: false), " one two")
        XCTAssertEqual(TextLogic.trim(" one two three", maxWords: 8, complete: true), " one two three")
        XCTAssertEqual(TextLogic.trim(" one two three", maxWords: 2, complete: true), " one two")
        XCTAssertEqual(TextLogic.trim("ing", maxWords: 8, complete: false), "ing")
    }
    func testWindowStartIsStableWhileTyping() {
        let a = String(repeating: "abcdefghij", count: 300)
        XCTAssertTrue(TextLogic.window(a + "x").hasPrefix(TextLogic.window(a)))
        XCTAssertEqual(TextLogic.window("short"), "short")
    }
}
