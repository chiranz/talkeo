import CTinyASR
import Foundation

public struct EngineError: LocalizedError {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Owns the loaded model. Load once and reuse it for every dictation.
public final class SpeechEngine: @unchecked Sendable {
    fileprivate let handle: OpaquePointer

    public init(modelsDirectory: URL, threads: UInt32 = 4) throws {
        var error = [CChar](repeating: 0, count: 512)
        guard let handle = tinyasr_load_file(modelsDirectory.appendingPathComponent("en-ru-uk.tzf").path,
                                             modelsDirectory.appendingPathComponent("silero_vad.onnx").path,
                                             &error, error.count)
        else { throw EngineError(message: String(cString: error)) }
        tinyasr_set_threads(handle, threads)
        self.handle = handle
    }

    deinit { tinyasr_free(handle) }

    public func makeSession(hints: [String]) throws -> SpeechSession {
        try SpeechSession(engine: self, hints: hints)
    }
}

/// One dictation. Not thread-safe: use it from a single serial queue.
public final class SpeechSession {
    private let engine: SpeechEngine
    private let handle: OpaquePointer
    private var transcript = Transcript()

    fileprivate init(engine: SpeechEngine, hints: [String]) throws {
        var error = [CChar](repeating: 0, count: 512)
        guard let handle = tinyasr_session_new(engine.handle, "en", nil, 0, 0, &error, error.count)
        else { throw EngineError(message: String(cString: error)) }
        self.engine = engine
        self.handle = handle
        // The engine uses 32 words. The newest are last in the dictionary, and matter most.
        let words = hints.flatMap { $0.split(separator: " ") }.suffix(32)
        if !words.isEmpty {
            // As the description: in a title the engine also listens for pairs of neighbours, which fill up the 32.
            tinyasr_session_set_context(handle, nil, words.joined(separator: " "), nil, 0)
        }
    }

    deinit { tinyasr_session_free(handle) }

    /// Feeds 16 kHz mono samples and returns the text heard so far.
    public func push(_ samples: [Float]) throws -> String {
        try apply(tinyasr_session_push(handle, samples, samples.count))
    }

    /// Ends the dictation. A second of silence, in microphone-sized pieces, lets the model hear that the last
    /// sentence is over; without it the text often ends in "..." instead of a full stop.
    public func finish() throws -> String {
        for _ in 0..<10 { _ = try push([Float](repeating: 0, count: 1_600)) }
        return try apply(tinyasr_session_finish(handle))
    }

    private func apply(_ json: UnsafePointer<CChar>?) throws -> String {
        guard let json else { throw EngineError(message: "The speech engine returned nothing.") }
        transcript.apply(try JSONDecoder().decode([Transcript.Event].self, from: Data(String(cString: json).utf8)))
        return transcript.text
    }
}
