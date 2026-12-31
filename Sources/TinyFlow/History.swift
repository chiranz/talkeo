import AppKit
import AVFoundation
import SwiftUI
import TinyFlowCore

/// Past dictations as the window shows them. Files are read and written on a background queue.
@MainActor
final class History: NSObject, ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []
    /// Taken off the list, but on disk until the chance to undo has passed.
    @Published private(set) var deleted: [HistoryEntry] = []
    @Published private(set) var copied: UUID?
    @Published private(set) var playing: UUID?
    @Published private(set) var isPaused = false
    /// From 0 to 1.
    @Published private(set) var progress = 0.0
    @Published private(set) var problem: String?

    nonisolated static let folder = URL.applicationSupportDirectory.appendingPathComponent("TinyFlow/History")
    private let undoTime: TimeInterval

    /// While the microphone is on, nothing is played, because it would be heard.
    var isListening = false { didSet { if isListening { stop() } } }

    private let store: HistoryStore
    private let queue = DispatchQueue(label: "tinyflow.history", qos: .utility)
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var cleanedOn: Date?
    /// Being deleted right now, so a list loaded just before may still have them.
    private var leaving: Set<UUID> = []
    private var forgetDeleted: DispatchWorkItem?
    private var forgetCopied: DispatchWorkItem?

    init(folder: URL = History.folder, undoTime: TimeInterval = 5) {
        self.undoTime = undoTime
        store = HistoryStore(root: folder)
        super.init()
        cleanUpDaily()
    }

    /// Also loads the list the first time. Cheap to call often.
    func cleanUpDaily() {
        if let cleanedOn, Calendar.current.isDateInToday(cleanedOn) { return }
        cleanedOn = Date()
        run { try $0.deleteExpired() }
        reload()
    }

    func reload() {
        run { $0.load() } then: { loaded in
            let hidden = self.leaving.union(self.deleted.map(\.id))
            self.entries = loaded.filter { !hidden.contains($0.id) }
        }
    }

    /// Keeps a dictation if, and as far as, the user turned that on.
    func keep(_ text: String, samples: [Int16], levels: [Float], settings: Settings) {
        guard settings.keepsHistory else { return }
        add(text, samples: settings.keepsAudio ? samples : [], levels: levels)
    }

    func add(_ text: String, samples: [Int16], levels: [Float]) {
        let time = Date()
        problem = nil
        run { try $0.add(text, samples: samples, levels: levels, at: time) } then: {
            self.entries.insert($0, at: 0)
            if !samples.isEmpty, $0.audio == nil { self.problem = "The recording could not be saved, only the text." }
        }
    }

    func change(_ entry: HistoryEntry, to text: String) {
        problem = nil
        run { try $0.change(entry, to: text) } then: { changed in
            if let index = self.entries.firstIndex(where: { $0.id == changed.id }) { self.entries[index] = changed }
        }
    }

    func copy(_ entry: HistoryEntry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        copied = entry.id
        AccessibilityNotification.Announcement("Copied").post()
        forgetCopied = after(1.2, replacing: forgetCopied) { $0.copied = nil }
    }

    func showAudioInFinder(_ entry: HistoryEntry) {
        if let url = store.audioURL(of: entry) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    // MARK: Deleting

    func delete(_ entry: HistoryEntry) {
        if playing == entry.id { stop() }
        entries.removeAll { $0.id == entry.id }
        deleted.append(entry)
        AccessibilityNotification.Announcement("Deleted. Press Command Z to undo.").post()
        forgetDeleted = after(undoTime, replacing: forgetDeleted) { $0.finishDeleting() }
    }

    func undoDelete() {
        entries = (entries + deleted).sorted { $0.time > $1.time }
        deleted = []
    }

    private func finishDeleting() {
        for entry in deleted {
            leaving.insert(entry.id)
            run { try $0.delete(entry) } then: { self.leaving.remove(entry.id) } failed: {
                // It is still there, so show it.
                self.leaving.remove(entry.id)
                self.reload()
            }
        }
        deleted = []
    }

    func deleteAll() {
        stop()
        problem = nil
        deleted = []
        entries = []
        run { try $0.deleteAll() }
        // Shows what is left if that failed.
        reload()
    }

    /// Before quitting: carry out a delete that could still be undone, and wait for the files.
    func finish() {
        finishDeleting()
        waitForFiles()
    }

    func waitForFiles() { queue.sync {} }

    // MARK: Playing

    func togglePlaying(_ entry: HistoryEntry) {
        guard !isListening else { return }
        if playing == entry.id, let player {
            isPaused = player.isPlaying
            if isPaused { player.pause() } else { player.play() }
            return
        }
        stop()
        guard let url = store.audioURL(of: entry) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            guard player.play() else { throw EngineError(message: "The recording could not be played.") }
            self.player = player
            playing = entry.id
            timer = .scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let player = self.player, !self.isPaused else { return }
                    self.progress = player.currentTime / max(player.duration, 0.01)
                }
            }
        } catch {
            report(error)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        if playing != nil { playing = nil }
        isPaused = false
        progress = 0
    }

    // MARK: Helpers

    private func run<Value>(_ work: @escaping (HistoryStore) throws -> Value, then done: @escaping @MainActor (Value) -> Void = { _ in },
                            failed: @escaping @MainActor () -> Void = {}) {
        queue.async { [store] in
            let result = Result { try work(store) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let value): done(value)
                    case .failure(let error):
                        self.report(error)
                        failed()
                    }
                }
            }
        }
    }

    private func report(_ error: Error) {
        problem = error.localizedDescription
        NSLog("TinyFlow history: \(error)")
    }

    private func after(_ seconds: TimeInterval, replacing old: DispatchWorkItem?,
                       _ action: @escaping @MainActor (History) -> Void) -> DispatchWorkItem {
        old?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self.map(action) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        return work
    }
}

extension History: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        DispatchQueue.main.async {
            MainActor.assumeIsolated { if self.player.map(ObjectIdentifier.init) == finished { self.stop() } }
        }
    }
}
