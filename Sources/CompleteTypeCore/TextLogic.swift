import Foundation

/// Pure text helpers, kept free of UI and model code so they can be tested.
public enum TextLogic {
    /// Splits text into a part the model reads and a tail it must reproduce first.
    /// The tail is the word being typed plus the spaces before it. Re-predicting it
    /// lets the model pick natural word tokens, so "recei" can become "receive".
    public static func splitForHealing(_ text: String) -> (context: String, required: String) {
        let maxTail = 32
        var i = text.endIndex
        var n = 0
        while i > text.startIndex, n < maxTail {
            let p = text.index(before: i)
            if text[p].isWhitespace { break }
            i = p; n += 1
        }
        if n == maxTail { return (text, "") }
        while i > text.startIndex {
            let p = text.index(before: i)
            if text[p] != " " { break }
            i = p
        }
        return (String(text[..<i]), String(text[i...]))
    }

    /// Keeps the end of long text. The start moves in large steps, so the model's
    /// cached work stays valid between keystrokes.
    public static func window(_ text: String, limit: Int = 2400, step: Int = 800) -> String {
        let count = text.count
        guard count > limit else { return text }
        let drop = ((count - limit) / step + 1) * step
        return String(text.dropFirst(min(drop, count - 1)))
    }

    /// The next word of a suggestion, including any spaces before it.
    public static func nextWord(_ s: String) -> String {
        var i = s.startIndex
        while i < s.endIndex, s[i].isWhitespace { i = s.index(after: i) }
        while i < s.endIndex, !s[i].isWhitespace { i = s.index(after: i) }
        return String(s[..<i])
    }

    /// Counts words, including a finished part of one such as "tions."
    public static func wordCount(_ s: String) -> Int { s.split(whereSeparator: \.isWhitespace).count }

    /// Cuts a completion before the first adjacent repetition of up to four words.
    /// Greedy decoding can otherwise repeat a confident word or phrase until the
    /// completion limit is reached.
    public static func stopBeforeRepeatedPattern(_ s: String) -> String {
        let words = s.split(whereSeparator: \.isWhitespace)
        guard words.count > 1 else { return stopBeforeRepeatedCharacterRun(s) }
        let normalized = words.map {
            String($0).trimmingCharacters(in: .punctuationCharacters).lowercased()
        }
        for second in 1..<words.count {
            let longest = min(4, second, words.count - second)
            guard longest > 0 else { continue }
            for length in stride(from: longest, through: 1, by: -1) {
                let first = second - length
                if (0..<length).allSatisfy({ normalized[first + $0] == normalized[second + $0] }) {
                    var prefix = String(s[..<words[second].startIndex])
                    while let last = prefix.last, last.isWhitespace { prefix.removeLast() }
                    return prefix
                }
            }
        }
        return stopBeforeRepeatedCharacterRun(s)
    }

    /// Some decode loops have no spaces (for example, "mnopqrstmnopqrst...").
    /// Stop after one copy of a 4+ character pattern repeated twice, or a shorter
    /// pattern repeated six times, which avoids flagging ordinary short sequences.
    /// Checking only the last 128 characters keeps this inexpensive per token.
    private static func stopBeforeRepeatedCharacterRun(_ s: String) -> String {
        for word in s.split(whereSeparator: \.isWhitespace) {
            let offset = max(0, word.count - 128)
            let chars = Array(word.suffix(128))
            guard chars.count >= 8 else { continue }
            for start in chars.indices {
                let longest = min(32, (chars.count - start) / 2)
                guard longest > 0 else { continue }
                for length in 1...longest {
                    let repeats = length >= 4 ? 2 : 6
                    guard start + length * repeats <= chars.count else { continue }
                    let first = start..<(start + length)
                    if (1..<repeats).allSatisfy({ repetition in
                        chars[first].elementsEqual(chars[(start + length * repetition)..<(start + length * (repetition + 1))])
                    }) {
                        let end = word.index(word.startIndex, offsetBy: offset + start + length)
                        return String(s[..<end])
                    }
                }
            }
        }
        return s
    }

    /// If the user typed (or accepted) part of a suggestion, returns what is left.
    /// Returns nil when the text no longer follows the suggestion.
    public static func remainder(anchor: String, suggestion: String, now: String) -> String? {
        let key = String(anchor.suffix(120))
        for n in 0...suggestion.count {
            let typed = String(suggestion.prefix(n))
            if now.hasSuffix(key + typed), anchor.count > 120 || now.count == anchor.count + n {
                return String(suggestion.dropFirst(n))
            }
        }
        return nil
    }

    /// Limits a completion to whole words.
    public static func trim(_ s: String, maxWords: Int, complete: Bool) -> String {
        var rest = s, out = "", words = 0
        while !rest.isEmpty, words < maxWords {
            let w = nextWord(rest)
            rest = String(rest.dropFirst(w.count))
            // Without a natural stop, the last word may be cut off.
            if rest.isEmpty, !complete, words > 0 { break }
            out += w; words += 1
        }
        while let l = out.last, l.isWhitespace { out.removeLast() }
        return out
    }
}
