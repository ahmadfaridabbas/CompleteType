import Foundation

/// Phrases learned from accepted suggestions. Used only when the user turns learning on.
public struct PhraseMemory: Codable, Equatable, Sendable {
    struct Phrase: Codable, Equatable, Sendable {
        var text: String
        var count: Int
        var last: Date
    }
    static let limit = 500
    static let leadWords = 4
    private(set) var phrases: [Phrase] = []

    public init() {}
    public var count: Int { phrases.count }

    // MARK: Learning

    /// Remembers accepted text together with the few words before it on the same line.
    /// Returns false when there was nothing suitable to keep.
    @discardableResult
    public mutating func learn(before: String, accepted: String, now: Date = .now) -> Bool {
        let line = before.suffix(200).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last ?? ""
        var start = line.endIndex, words = 0
        while start > line.startIndex {
            let p = line.index(before: start)
            if line[p] == " ", start < line.endIndex, line[start] != " " {
                words += 1
                if words == Self.leadWords { break }
            }
            start = p
        }
        let text = (line[start...] + accepted).trimmingCharacters(in: .whitespacesAndNewlines)
        guard TextLogic.wordCount(text) >= 3, text.count <= 240, !Self.looksPrivate(text) else { return false }
        if let i = phrases.firstIndex(where: { $0.text.lowercased() == text.lowercased() }) {
            phrases[i] = Phrase(text: text, count: phrases[i].count + 1, last: now)
        } else {
            phrases.append(Phrase(text: text, count: 1, last: now))
        }
        if phrases.count > Self.limit {
            // Forget the least used first, then the oldest, but never the newest.
            let i = phrases.indices.dropLast().min { (phrases[$0].count, phrases[$0].last) < (phrases[$1].count, phrases[$1].last) }!
            phrases.remove(at: i)
        }
        return true
    }

    /// Numbers, addresses and long codes are the likeliest secrets, so they are not kept.
    static func looksPrivate(_ s: String) -> Bool {
        if s.contains("@") || s.contains("://") { return true }
        if s.filter(\.isNumber).count >= 4 { return true }
        return s.split(whereSeparator: \.isWhitespace).contains { $0.count > 30 }
    }

    // MARK: Using

    /// The usual way to go on from this text, if the user has gone on that way at least twice.
    public func recall(after text: String) -> String? {
        let tail = Array(text.suffix(160).lowercased())
        guard let end = tail.last else { return nil }
        var found: [(next: String, rest: String, count: Int)] = []
        for p in phrases {
            let chars = Array(p.text), low = chars.map { Character($0.lowercased().first.map(String.init) ?? " ") }
            // The latest point in the phrase that the text has reached.
            for n in stride(from: chars.count - 1, to: 7, by: -1) where low[n - 1] == end {
                guard let from = Self.matchStart(low, n, tail), low[from..<n].split(separator: " ").count >= 2 else { continue }
                let rest = String(chars[n...])
                found.append((TextLogic.nextWord(rest).lowercased(), rest, p.count))
                break
            }
        }
        let total = found.reduce(0) { $0 + $1.count }
        let groups = Dictionary(grouping: found, by: \.next)
        guard let best = groups.values.max(by: { a, b in a.reduce(0) { $0 + $1.count } < b.reduce(0) { $0 + $1.count } }) else { return nil }
        let support = best.reduce(0) { $0 + $1.count }
        guard support >= 2, support * 2 > total else { return nil }
        return best.max { ($0.count, $0.rest) < ($1.count, $1.rest) }?.rest
    }

    /// Finds where in the phrase a match ending at `n` begins. It must cover whole words
    /// and be at least 8 characters long.
    private static func matchStart(_ phrase: [Character], _ n: Int, _ tail: [Character]) -> Int? {
        var k = 0
        while k < n, k < tail.count, phrase[n - 1 - k] == tail[tail.count - 1 - k] { k += 1 }
        while k >= 8 {
            let phraseEdge = n == k || phrase[n - k - 1] == " "
            let tailEdge = tail.count == k || tail[tail.count - k - 1].isWhitespace
            if phraseEdge, tailEdge, phrase[n - k] != " " { return n - k }
            k -= 1
        }
        return nil
    }

    /// A few often-used phrases that show the model how the user writes.
    public func examples(limit: Int = 8) -> [String] {
        phrases.filter { $0.count >= 2 }.sorted { ($0.count, $0.last) > ($1.count, $1.last) }.prefix(limit).map(\.text)
    }

    // MARK: Storage

    public static func load(from url: URL) -> PhraseMemory {
        guard let d = try? Data(contentsOf: url) else { return PhraseMemory() }
        return (try? JSONDecoder().decode(PhraseMemory.self, from: d)) ?? PhraseMemory()
    }

    /// Readable only by this user, and left out of backups so erasing really erases.
    public func save(to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        var u = url, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try u.setResourceValues(v)
    }
}
