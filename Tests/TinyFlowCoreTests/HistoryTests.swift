import AVFoundation
import XCTest
@testable import TinyFlowCore

final class HistoryTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("tinyflow-history-\(UUID())")
    private lazy var store = HistoryStore(root: root)

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func names(in day: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(day).path).sorted()
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    func testEntriesComeBackNewestFirst() throws {
        let now = Date()
        try _ = store.add("first \"quoted\"\nsecond line / नेपाली", at: now.addingTimeInterval(-86_400))
        let last = try store.add("last", at: now)
        let loaded = HistoryStore(root: root).load()
        XCTAssertEqual(loaded.map(\.text), ["last", "first \"quoted\"\nsecond line / नेपाली"])
        XCTAssertEqual(loaded[0].id, last.id)
        XCTAssertEqual(loaded[0].time.timeIntervalSince(now), 0, accuracy: 0.01)
        XCTAssertNil(loaded[0].audio)
    }

    func testOnlyTheUserCanReadTheFilesAndBackupsSkipThem() throws {
        let entry = try store.add("private", samples: [Int16](repeating: 0, count: 16_000), levels: [0])
        XCTAssertEqual(try permissions(root.appendingPathComponent(entry.day)), 0o700)
        XCTAssertEqual(try permissions(root.appendingPathComponent(entry.day).appendingPathComponent("entries.jsonl")), 0o600)
        XCTAssertEqual(try permissions(XCTUnwrap(store.audioURL(of: entry))), 0o600)
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testRecordingCanBePlayedBack() throws {
        let tone = (0..<32_000).map { Int16(12_000 * sin(Double($0) * 2 * .pi * 440 / 16_000)) }
        let entry = try store.add("tone", samples: tone, levels: [0.2, 0.9])
        let url = try XCTUnwrap(store.audioURL(of: entry))
        XCTAssertEqual(try AVAudioPlayer(contentsOf: url).duration, 2, accuracy: 0.2)
        let file = try AVAudioFile(forReading: url)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 32_000))
        try file.read(into: buffer)
        let middle = UnsafeBufferPointer(start: buffer.floatChannelData![0] + 8_000, count: 16_000)
        XCTAssertEqual(sqrt(middle.reduce(0) { $0 + $1 * $1 } / 16_000), 0.26, accuracy: 0.03)
        XCTAssertEqual(entry.bars?.count, 40)
        XCTAssertEqual(entry.bars?.first, 0.2)
        XCTAssertEqual(entry.bars?.last, 0.9)
        let loaded = try XCTUnwrap(HistoryStore(root: root).load().first)
        XCTAssertEqual(loaded.audio, entry.audio)
        XCTAssertEqual(loaded.bars, entry.bars)
    }

    func testTextIsKeptIfTheRecordingCannotBeSaved() throws {
        // The list can still be added to in a read-only folder, but no recording can be created there.
        let first = try store.add("first")
        let folder = root.appendingPathComponent(first.day).path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
        let entry = try store.add("second", samples: [Int16](repeating: 0, count: 16_000), levels: [1])
        XCTAssertNil(entry.audio)
        XCTAssertEqual(Set(store.load().map(\.text)), ["first", "second"])
    }

    func testDeletingOneEntryKeepsTheOthers() throws {
        let now = Date()
        let sound = [Int16](repeating: 100, count: 16_000)
        let one = try store.add("one", samples: sound, levels: [1], at: now)
        let two = try store.add("two", samples: sound, levels: [1], at: now.addingTimeInterval(0.01))
        try store.delete(one)
        XCTAssertEqual(store.load().map(\.text), ["two"])
        XCTAssertEqual(try names(in: two.day), [two.audio!, "entries.jsonl"].sorted())
        XCTAssertEqual(try permissions(root.appendingPathComponent(two.day).appendingPathComponent("entries.jsonl")), 0o600)
        try store.delete(two)
        XCTAssertEqual(store.load(), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testChangingOneEntry() throws {
        let one = try store.add("the postguzz table", samples: [Int16](repeating: 0, count: 16_000), levels: [1])
        try _ = store.add("two", at: one.time.addingTimeInterval(-1))
        let changed = try store.change(one, to: "the Postgres table")
        let loaded = HistoryStore(root: root).load()
        XCTAssertEqual(loaded.map(\.text), ["the Postgres table", "two"])
        XCTAssertEqual(loaded[0].id, one.id)
        XCTAssertEqual(loaded[0].audio, one.audio)
        XCTAssertEqual(changed.text, "the Postgres table")
    }

    private func set(_ permissions: Int, _ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
    }

    func testAListThatCannotBeReadIsNotOverwritten() throws {
        let entry = try store.add("one")
        _ = try store.add("two")
        let list = root.appendingPathComponent(entry.day).appendingPathComponent("entries.jsonl")
        try set(0o000, list)
        XCTAssertThrowsError(try store.change(entry, to: "changed"))
        XCTAssertThrowsError(try store.delete(entry))
        try set(0o600, list)
        XCTAssertEqual(Set(store.load().map(\.text)), ["one", "two"])
    }

    func testNoRecordingIsLeftWithoutItsText() throws {
        let entry = try store.add("one")
        let list = root.appendingPathComponent(entry.day).appendingPathComponent("entries.jsonl")
        try set(0o400, list)
        XCTAssertThrowsError(try store.add("two", samples: [Int16](repeating: 0, count: 16_000), levels: [1]))
        XCTAssertEqual(try names(in: entry.day), ["entries.jsonl"])
    }

    func testDeletingAfterTheRecordingWasRemovedInFinder() throws {
        let entry = try store.add("one", samples: [Int16](repeating: 0, count: 16_000), levels: [1])
        _ = try store.add("two")
        try FileManager.default.removeItem(at: XCTUnwrap(store.audioURL(of: entry)))
        try store.delete(entry)
        XCTAssertEqual(store.load().map(\.text), ["two"])
    }

    func testDeleteAllDeletesWhatItCan() throws {
        // Each in turn, because the folders come in any order.
        for stuck in 0..<4 {
            let days = try (0..<4).map { try store.add("\($0)", at: Date().addingTimeInterval(Double($0) * -86_400)).day }
            let folder = root.appendingPathComponent(days[stuck])
            try set(0o500, folder)
            defer { try? set(0o700, folder) }
            XCTAssertThrowsError(try store.deleteAll())
            XCTAssertEqual(store.load().map(\.text), ["\(stuck)"])
            try set(0o700, folder)
            try store.deleteAll()
        }
    }

    func testHalfWrittenLineLosesOnlyItself() throws {
        let entry = try store.add("before")
        let list = root.appendingPathComponent(entry.day).appendingPathComponent("entries.jsonl")
        let file = try FileHandle(forWritingTo: list)
        try file.seekToEnd()
        try file.write(contentsOf: Data(#"{"id":"12"#.utf8))
        try file.close()
        try _ = store.add("after")
        XCTAssertEqual(Set(store.load().map(\.text)), ["before", "after"])
    }

    func testOldDaysExpireAndOtherFilesStay() throws {
        let now = Date()
        func daysAgo(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: now)! }
        for days in [0, 30, 31, 200] { try _ = store.add("\(days)", at: daysAgo(days)) }
        try Data().write(to: root.appendingPathComponent("notes.txt"))
        try store.deleteExpired(now: now)
        XCTAssertEqual(store.load().map(\.text), ["0", "30"])
        try store.deleteAll()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["notes.txt"])
    }
}
