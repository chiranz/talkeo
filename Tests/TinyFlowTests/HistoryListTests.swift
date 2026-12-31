import XCTest
@testable import TinyFlow
@testable import TinyFlowCore

/// The list in the window, and whether the files follow it.
@MainActor
final class HistoryListTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tinyflow-list-\(UUID())")

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private var onDisk: [String] { HistoryStore(root: folder).load().map(\.text) }

    private func open(_ texts: String..., undoTime: TimeInterval = 5) async throws -> History {
        let store = HistoryStore(root: folder)
        for (index, text) in texts.enumerated() { _ = try store.add(text, at: Date().addingTimeInterval(Double(-index))) }
        let history = History(folder: folder, undoTime: undoTime)
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), texts)
        return history
    }

    /// Waits until the background queue and what it reports back are done.
    private func settle(_ history: History) async throws {
        for _ in 0..<3 {
            history.waitForFiles()
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    func testUndoBringsBackEverythingDeletedInARow() async throws {
        let history = try await open("a", "b", "c", "d")
        for text in ["b", "d", "a"] { history.delete(history.entries.first { $0.text == text }!) }
        XCTAssertEqual(history.entries.map(\.text), ["c"])
        history.undoDelete()
        XCTAssertEqual(history.entries.map(\.text), ["a", "b", "c", "d"])
        history.finish()
        XCTAssertEqual(onDisk, ["a", "b", "c", "d"])
    }

    func testQuittingCarriesOutDeletes() async throws {
        let history = try await open("a", "b", "c")
        history.delete(history.entries[0])
        history.delete(history.entries[0])
        XCTAssertEqual(onDisk, ["a", "b", "c"], "still possible to undo")
        history.finish()
        XCTAssertEqual(onDisk, ["c"])
    }

    func testDeleteIsFinalAfterAWhile() async throws {
        let history = try await open("a", "b", undoTime: 0.05)
        history.delete(history.entries[0])
        try await Task.sleep(for: .milliseconds(200))
        try await settle(history)
        XCTAssertEqual(history.deleted, [])
        XCTAssertEqual(onDisk, ["b"])
    }

    func testReloadDoesNotBringBackDeletedEntries() async throws {
        let history = try await open("a", "b", "c")
        history.delete(history.entries[0])
        history.reload()
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["b", "c"])
        // The deletion starts while a list that still has the entry is on its way.
        history.reload()
        history.finish()
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["b", "c"])
    }

    func testNewDictationGoesOnTopAndIsSaved() async throws {
        let history = try await open("old")
        history.add("new", samples: [], levels: [])
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["new", "old"])
        XCTAssertEqual(onDisk, ["new", "old"])
    }

    func testChangedTextShowsAndIsSaved() async throws {
        let history = try await open("a", "postguzz")
        history.change(history.entries[1], to: "Postgres")
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["a", "Postgres"])
        XCTAssertEqual(onDisk, ["a", "Postgres"])
    }

    func testDeleteAll() async throws {
        let history = try await open("a", "b")
        history.delete(history.entries[0])
        history.deleteAll()
        try await settle(history)
        XCTAssertEqual(history.entries, [])
        XCTAssertEqual(history.deleted, [])
        XCTAssertEqual(onDisk, [])
    }

    func testFailedDeleteAllShowsWhatIsLeft() async throws {
        let history = try await open("a")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        let day = folder.appendingPathComponent(history.entries[0].day).path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: day)
        defer {
            for path in [folder.path, day] { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
        }
        history.deleteAll()
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["a"])
        XCTAssertNotNil(history.problem)

        for path in [folder.path, day] { try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
        history.deleteAll()
        try await settle(history)
        XCTAssertEqual(history.entries, [])
        XCTAssertNil(history.problem)
    }

    func testFailedDeleteShowsTheEntryAgain() async throws {
        let history = try await open("a", "b")
        let day = folder.appendingPathComponent(history.entries[0].day).path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: day)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: day) }
        history.delete(history.entries[0])
        history.finish()
        try await settle(history)
        XCTAssertEqual(history.entries.map(\.text), ["a", "b"])
        XCTAssertNotNil(history.problem)
    }

    func testOnlyWhatTheUserTurnedOnIsKept() async throws {
        let name = "tinyflow.tests.\(UUID())"
        let settings = Settings(defaults: try XCTUnwrap(UserDefaults(suiteName: name)))
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let history = try await open()
        let sound = [Int16](repeating: 0, count: 16_000)
        settings.keepsAudio = true
        history.keep("off", samples: sound, levels: [1], settings: settings)
        try await settle(history)
        XCTAssertEqual(onDisk, [], "history is off until it is turned on")
        settings.keepsHistory = true
        settings.keepsAudio = false
        history.keep("text", samples: sound, levels: [1], settings: settings)
        try await settle(history)
        XCTAssertNil(try XCTUnwrap(history.entries.first).audio)
        settings.keepsAudio = true
        history.keep("both", samples: sound, levels: [1], settings: settings)
        try await settle(history)
        XCTAssertNotNil(try XCTUnwrap(history.entries.first).audio)
        XCTAssertEqual(onDisk, ["both", "text"])
    }

    func testAnUndeletableOldDayDoesNotHideTheRest() async throws {
        let old = try HistoryStore(root: folder).add("old", at: Date().addingTimeInterval(-60 * 86_400))
        let day = folder.appendingPathComponent(old.day).path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: day)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: day) }
        _ = try HistoryStore(root: folder).add("today")
        let history = History(folder: folder)
        try await settle(history)
        XCTAssertEqual(history.entries.first?.text, "today")
        XCTAssertNotNil(history.problem)
    }

    func testNothingPlaysWhileListening() async throws {
        let store = HistoryStore(root: folder)
        _ = try store.add("silence", samples: [Int16](repeating: 0, count: 160_000), levels: [0])
        let history = History(folder: folder)
        try await settle(history)
        let entry = try XCTUnwrap(history.entries.first)
        history.togglePlaying(entry)
        XCTAssertEqual(history.playing, entry.id)
        history.isListening = true
        XCTAssertNil(history.playing)
        history.togglePlaying(entry)
        XCTAssertNil(history.playing)
    }
}
