import CompleteTypeCore
import Foundation

/// Counts words completed for the user. Only the numbers are kept, never the words.
@MainActor
enum Stats {
    private static let d = UserDefaults.standard
    static var total: Int { d.integer(forKey: "wordsTotal") }
    static var today: Int { d.string(forKey: "wordsDay") == day ? d.integer(forKey: "wordsToday") : 0 }

    private static var day: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }

    static func add(_ accepted: String) {
        let n = TextLogic.wordCount(accepted)
        let t = today + n
        d.set(total + n, forKey: "wordsTotal")
        d.set(t, forKey: "wordsToday")
        d.set(day, forKey: "wordsDay")
    }
}
