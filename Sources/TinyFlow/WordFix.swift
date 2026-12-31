import SwiftUI
import TinyFlowCore

/// A dictation being corrected, and what can be learned from it. Kept outside the view, which forgets everything when
/// the other tab is shown.
@MainActor
final class WordFix: ObservableObject {
    typealias Note = (note: String, previousDictionary: String?)

    @Published var entry: UUID?
    @Published var draft = ""
    /// Still to be asked about, one at a time.
    @Published private(set) var corrections: [Correction] = []
    @Published var learned: Note?
    private var remembered: [String] = []
    private var dictionaryBefore = "", dictionaryAfter = ""

    func start(_ entry: HistoryEntry) {
        draft = entry.text
        self.entry = entry.id
    }

    func ask(about found: [Correction], lesson: (Correction) -> Correction.Lesson) {
        corrections = found.filter { lesson($0) != .nothing }
        remembered = []
        learned = corrections.isEmpty && !found.isEmpty ? ("Fixed here only, because these are ordinary words.", nil) : nil
    }

    /// `lesson` is nil for "just this once".
    func answer(_ correction: Correction, _ lesson: Correction.Lesson?, settings: Settings) {
        // A second click can arrive while the question fades out.
        guard corrections.first == correction else { return }
        if let lesson {
            // One Undo for all of them, but it must not take back what the user typed into the dictionary in between.
            if remembered.isEmpty || settings.dictionary != dictionaryAfter {
                remembered = []
                dictionaryBefore = settings.dictionary
            }
            settings.dictionary = correction.adding(lesson, to: settings.dictionary)
            dictionaryAfter = settings.dictionary
            remembered.append("“\(correction.wanted)”")
        }
        corrections.removeFirst()
        if corrections.isEmpty, !remembered.isEmpty {
            learned = ("Added \(remembered.formatted()) to your dictionary.", settings.dictionary == dictionaryAfter ? dictionaryBefore : nil)
        }
    }
}
