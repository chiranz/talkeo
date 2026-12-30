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
        for (heard, wanted) in replacements {
            let words = heard.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
            let pattern = "(?<![\\p{L}\\p{N}])" + words.joined(separator: "\\s+") + "(?![\\p{L}\\p{N}])"
            text = text.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: wanted),
                                             options: [.regularExpression, .caseInsensitive])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
