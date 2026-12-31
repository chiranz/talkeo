import Foundation

/// Something the user changed in a dictation: what was heard, and what it should have been.
public struct Correction: Equatable, Sendable {
    public let heard: String
    public let wanted: String
    /// Then a capital first letter says nothing about the word.
    var startsSentence = false

    /// What can safely be learned from it.
    public enum Lesson: Equatable, Sendable {
        /// Always write `wanted` for `heard`.
        case replace
        /// Only listen for `wanted`: `heard` can be right too, and must keep working.
        case listen
        case nothing
    }

    private static let maximumWords = 3

    /// Compares the text before and after. Longer changes are rewrites, not misheard words, and are left out.
    public static func all(from old: String, to new: String) -> [Correction] {
        let before = words(of: old), after = words(of: new)
        var removed = IndexSet(), added = IndexSet()
        for change in after.map(\.text).difference(from: before.map(\.text)) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var result: [Correction] = []
        var i = 0, j = 0
        while i < before.count || j < after.count {
            var heard: [Word] = [], wanted: [Word] = []
            while removed.contains(i) { heard.append(before[i]); i += 1 }
            while added.contains(j) { wanted.append(after[j]); j += 1 }
            if heard.isEmpty, wanted.isEmpty { i += 1; j += 1; continue }
            guard (1...maximumWords).contains(heard.count), (1...maximumWords).contains(wanted.count) else { continue }
            // With as many words as before, each was probably corrected by itself.
            let pairs = heard.count == wanted.count ? zip(heard, wanted).map { ([$0], [$1]) } : [(heard, wanted)]
            for (heard, wanted) in pairs {
                let correction = Correction(heard: heard.map(\.text).joined(separator: " ").lowercased(),
                                            wanted: wanted.map(\.text).joined(separator: " "),
                                            startsSentence: wanted[0].startsSentence)
                let isKnown = result.contains { $0.heard == correction.heard && $0.wanted == correction.wanted }
                if correction.isWorthLearning, !isKnown { result.append(correction) }
            }
        }
        return result
    }

    /// `isSpelledRight` asks a spelling dictionary, in which names count only with their capital.
    public func lesson(isSpelledRight: (String) -> Bool) -> Lesson {
        let heardWords = heard.split(separator: " ").map(String.init)
        guard heardWords.allSatisfy({ isSpelledRight($0) || isSpelledRight($0.capitalized) }) else {
            // "vercel" changed to "Railway" is a change of mind.
            return soundsAlike ? .replace : canBeHint ? .listen : .nothing
        }

        // Everything heard is ordinary, so it takes a name or an unusual word to be worth learning.
        let isWantedOrdinary = wanted.lowercased().split(separator: " ").map(String.init).allSatisfy(isSpelledRight)
        let capitals = wanted.dropFirst(startsSentence ? 1 : 0).contains(where: \.isUppercase)
        let saysNothing = wanted.lowercased() == heard || !capitals
        if isWantedOrdinary, saysNothing { return .nothing }
        if heardWords.count == 1 { return canBeHint ? .listen : .nothing }
        // "pie torch" is a misheard "PyTorch", but "next week" is not a misheard "Monday".
        return soundsAlike && !wanted.contains(where: { "'’".contains($0) }) ? .replace : .nothing
    }

    /// At most half of the letters differ.
    private var soundsAlike: Bool {
        let a = Array(heard.filter(\.isLetter)), b = Array(wanted.lowercased().filter(\.isLetter))
        var row = Array(0...b.count)
        for i in a.indices {
            var diagonal = row[0]
            row[0] = i + 1
            for j in b.indices {
                let change = diagonal + (a[i] == b[j] ? 0 : 1)
                diagonal = row[j + 1]
                row[j + 1] = min(change, row[j] + 1, diagonal + 1)
            }
        }
        return row[b.count] * 2 <= max(a.count, b.count)
    }

    /// The dictionary with the lesson added at the end, in place of an older rule for the same words.
    public func adding(_ lesson: Lesson, to dictionary: String) -> String {
        guard lesson != .nothing else { return dictionary }
        // Not at "\n", because in text from Windows "\r\n" is one character.
        var lines = dictionary.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        if canBeHint, !lines.contains(where: { $0.trimmingCharacters(in: .whitespaces) == wanted }) { lines.append(wanted) }
        if lesson == .replace {
            lines.removeAll { WordList(parsing: $0).replacements.first?.heard.lowercased() == heard }
            lines.append("\(heard) => \(wanted)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The engine cannot listen for very short words or ones with signs in them, such as "Next.js".
    private var canBeHint: Bool {
        wanted.split(separator: " ").allSatisfy { $0.count >= 3 && $0.allSatisfy(\.isLetter) }
    }

    private var isWorthLearning: Bool {
        guard heard.contains(where: \.isLetter), !wanted.isEmpty, !heard.hasPrefix("#"),
              !heard.contains("=>"), !wanted.contains("=>") else { return false }
        // "test" to "tests" is the speaker's grammar, not a misheard word.
        let (short, long) = heard.count < wanted.count ? (heard, wanted.lowercased()) : (wanted.lowercased(), heard)
        return !(long.hasPrefix(short) && ["s", "es", "'s", "’s", "d", "ed", "ing", "ly"].contains(String(long.dropFirst(short.count))))
    }

    private struct Word { let text: String; let startsSentence: Bool }

    private static func words(of text: String) -> [Word] {
        var startsSentence = true
        return text.split(whereSeparator: \.isWhitespace).compactMap { raw in
            let word = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?…\"'“”‘’()[]"))
            guard !word.isEmpty else { return nil }
            defer { startsSentence = raw.contains { ".!?…".contains($0) } && !raw.last!.isLetter }
            return Word(text: word, startsSentence: startsSentence)
        }
    }
}
