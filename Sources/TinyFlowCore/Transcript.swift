/// Folds the engine's events into the text heard so far.
struct Transcript {
    struct Word: Decodable {
        let text: String
        var join: Bool?
    }

    struct Event: Decodable {
        let type: String
        var words: [Word]?
        var open: [Word]?
        var tail: [Word]?
    }

    private var committed: [Word] = []
    private var pending: [Word] = []

    mutating func apply(_ events: [Event]) {
        for event in events {
            switch event.type {
            case "commit":
                committed += event.words ?? []
                pending = []
            case "replace":
                committed = event.words ?? []
                pending = []
            case "partial":
                pending = (event.open ?? []) + (event.tail ?? [])
            default:
                break
            }
        }
    }

    var text: String {
        (committed + pending).reduce(into: "") { text, word in
            if !text.isEmpty, word.join != true { text += " " }
            text += word.text
        }
    }
}
