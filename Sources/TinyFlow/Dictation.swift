import AppKit
import TinyFlowCore

/// Runs a dictation from key press to inserted text, and tells the bar what to show.
@MainActor
final class Dictation: ObservableObject {
    enum Phase: Equatable {
        case idle, holding, handsFree, transcribing
        case message(String)

        var isListening: Bool { self == .holding || self == .handsFree }
    }

    static let barCount = 15
    private static let maximumLength: TimeInterval = 20 * 60

    @Published private(set) var phase = Phase.idle
    @Published private(set) var levels = [Float](repeating: 0, count: barCount)
    private(set) var lastText: String?

    var onHandsFreeFromBar: (Bool) -> Void = { _ in }
    var onNeedsPermission: () -> Void = {}

    private let settings: Settings
    private let permissions: Permissions
    private let inserter = Inserter()
    private let speech = SpeechWorker()
    private var recording: Recording?
    private var reset: DispatchWorkItem?

    init(settings: Settings, permissions: Permissions) {
        self.settings = settings
        self.permissions = permissions
    }

    func handle(_ action: HotkeyMachine.Action) {
        switch action {
        case .none: break
        case .start: start(.holding)
        case .startHandsFree: start(.handsFree)
        case .goHandsFree: if recording != nil { show(.handsFree) }
        case .finish: finish()
        case .cancel: cancel()
        }
    }

    func startFromBar() { onHandsFreeFromBar(true); start(.handsFree) }
    func finishFromBar() { onHandsFreeFromBar(false); finish() }
    func cancelFromBar() { onHandsFreeFromBar(false); cancel() }

    private func start(_ phase: Phase) {
        guard recording == nil else { return }
        guard permissions.allGranted else {
            onHandsFreeFromBar(false)
            onNeedsPermission()
            return
        }
        levels = Array(repeating: 0, count: Self.barCount)
        let recording = Recording(speech: speech, hints: settings.words.hints)
        self.recording = recording
        recording.onLevel = { [weak self, weak recording] level in
            guard let self, self.recording === recording else { return }
            self.levels.removeFirst()
            self.levels.append(level)
        }
        recording.onFailure = { [weak self, weak recording] message in
            guard let self, self.recording === recording else { return }
            self.recording = nil
            self.onHandsFreeFromBar(false)
            self.show(.message(message), for: 3)
        }
        recording.start()
        show(phase)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maximumLength) { [weak self, weak recording] in
            guard let self, let recording, self.recording === recording else { return }
            self.finishFromBar()
        }
    }

    private func finish() {
        guard let recording else { return }
        self.recording = nil
        show(.transcribing)
        recording.finish { [weak self] result in
            guard let self else { return }
            let isCurrent = self.recording == nil
            switch result {
            case .success(let raw):
                let text = self.settings.words.polish(raw)
                guard !text.isEmpty else {
                    if isCurrent { self.show(.message(recording.heardSound ? "Didn’t catch that" : "No sound from the microphone"), for: 2) }
                    return
                }
                self.lastText = text
                let outcome = self.inserter.insert(text)
                if isCurrent { self.report(outcome) }
            case .failure(let error):
                if isCurrent { self.show(.message(error.localizedDescription), for: 3) }
            }
        }
    }

    private func cancel() {
        guard let recording else { return }
        recording.cancel()
        self.recording = nil
        show(.idle)
    }

    func pasteLast() {
        guard recording == nil else { return }
        guard let lastText else { return show(.message("Nothing dictated yet"), for: 2) }
        inserter.whenKeysAreReleased { [weak self] in
            guard let self else { return }
            let outcome = self.inserter.insert(lastText)
            if self.recording == nil { self.report(outcome) }
        }
    }

    func copyLast() {
        if let lastText { inserter.copy(lastText) }
    }

    private func report(_ outcome: Inserter.Outcome) {
        switch outcome {
        case .pasted: show(.idle)
        case .copied: show(.message("Copied. Click a text box, then ⌘V"), for: 4)
        case .passwordField: show(.message("Password field, so nothing was typed"), for: 3)
        }
    }

    private func show(_ phase: Phase, for seconds: TimeInterval? = nil) {
        reset?.cancel()
        self.phase = phase
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.phase = .idle }
        reset = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

/// Holds the model. Everything here happens on its queue, so loading never blocks the keyboard.
final class SpeechWorker {
    let queue = DispatchQueue(label: "tinyflow.speech", qos: .userInteractive)
    private var loaded: Result<SpeechEngine, Error>?

    init() {
        queue.async {
            self.loaded = Result {
                try SpeechEngine(modelsDirectory: Bundle.main.resourceURL!.appendingPathComponent("Models"))
            }
        }
    }

    func makeSession(hints: [String]) throws -> SpeechSession {
        try loaded!.get().makeSession(hints: hints)
    }
}

/// One stretch of speech: microphone on one queue, recognition on another.
private final class Recording {
    /// People let go of the key slightly before the last word ends.
    private static let tail: TimeInterval = 0.15

    var onLevel: @MainActor (Float) -> Void = { _ in }
    var onFailure: @MainActor (String) -> Void = { _ in }
    /// Read on the main thread, once recognition has finished.
    private(set) var heardSound = false

    private let speech: SpeechWorker
    private let hints: [String]
    private let microphone = Microphone()
    private var session: SpeechSession?
    private var failure: Error?

    init(speech: SpeechWorker, hints: [String]) {
        self.speech = speech
        self.hints = hints
    }

    func start() {
        speech.queue.async { self.attempt { self.session = try self.speech.makeSession(hints: self.hints) } }
        Microphone.queue.async { [weak self] in
            guard let self else { return }
            do {
                try self.microphone.start(onSamples: { [weak self] in self?.receive($0) },
                                          onFailure: { [weak self] in self?.fail($0) })
            } catch {
                self.fail(error)
            }
        }
    }

    private func receive(_ samples: [Float]) {
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
        let level = min(max((10 * log10(power + 1e-9) + 55) / 40, 0), 1)
        DispatchQueue.main.async { MainActor.assumeIsolated { self.onLevel(level) } }
        speech.queue.async {
            if power > 1e-8 { self.heardSound = true }
            self.attempt { _ = try self.session?.push(samples) }
        }
    }

    func finish(_ completion: @escaping @MainActor (Result<String, Error>) -> Void) {
        Microphone.queue.asyncAfter(deadline: .now() + Self.tail) {
            self.microphone.stop()
            self.speech.queue.async {
                let result = Result { () throws -> String in
                    if let failure = self.failure { throw failure }
                    return try self.session?.finish() ?? ""
                }
                self.session = nil
                DispatchQueue.main.async { MainActor.assumeIsolated { completion(result) } }
            }
        }
    }

    func cancel() {
        Microphone.queue.async {
            self.microphone.stop()
            self.speech.queue.async { self.session = nil }
        }
    }

    private func fail(_ error: Error) {
        microphone.stop()
        speech.queue.async { self.attempt { throw error } }
    }

    private func attempt(_ work: () throws -> Void) {
        guard failure == nil else { return }
        do { try work() } catch {
            failure = error
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onFailure(error.localizedDescription) } }
        }
    }
}
