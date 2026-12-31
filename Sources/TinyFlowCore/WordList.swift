import Foundation

/// The user's dictionary. A plain line is a word to listen for; "heard => wanted" is a replacement.
public struct WordList: Equatable {
    public var hints: [String] = []
    public var replacements: [(heard: String, wanted: String)] = []

    public static func == (a: WordList, b: WordList) -> Bool {
        a.hints == b.hints && a.replacements.elementsEqual(b.replacements, by: ==)
    }

    public init(parsing file: String) {
        for line in file.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let arrow = line.range(of: "=>") else { hints.append(line); continue }
            let heard = line[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
            let wanted = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
            if !heard.isEmpty { replacements.append((heard, wanted)) }
        }
        // Longer phrases first, so "next js app" wins over "next js".
        replacements.sort { $0.heard.count > $1.heard.count }
    }

    /// Final clean-up before the text is inserted.
    public func polish(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // The engine ends an unfinished sentence with "...".
        for mark in ["...", "…"] where text.hasSuffix(mark) { text.removeLast(mark.count) }
        return replace(in: text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// In one pass, so that a rule never changes what another one wrote.
    private func replace(in text: String) -> String {
        let phrases = replacements.map { rule in
            let words = rule.heard.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
            // An apostrophe can be straight or curly, depending on where the line was typed.
            return "(" + words.joined(separator: "\\s+").replacingOccurrences(of: "['’]", with: "['’]", options: .regularExpression) + ")"
        }
        let pattern = "(?<![\\p{L}\\p{N}])(?:" + phrases.joined(separator: "|") + ")(?![\\p{L}\\p{N}])"
        guard !phrases.isEmpty, let rules = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }
        let result = NSMutableString(string: text)
        // From the end, so that the places of the earlier ones stay right.
        for match in rules.matches(in: text, range: NSRange(location: 0, length: result.length)).reversed() {
            guard let rule = replacements.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }) else { continue }
            result.replaceCharacters(in: match.range, with: replacements[rule].wanted)
        }
        return result as String
    }
}
