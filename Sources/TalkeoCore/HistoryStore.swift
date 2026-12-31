import AVFoundation

/// One past dictation: a line in `<day>/entries.jsonl`, perhaps with a recording next to it.
public struct HistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let time: Date
    public internal(set) var text: String
    /// Name of the recording, in the same folder.
    public internal(set) var audio: String?
    /// Loudness over time, from 0 to 1, for drawing the recording.
    public internal(set) var bars: [Float]?
    /// The folder it is in. Kept because the day of `time` changes when the user travels.
    public internal(set) var day = ""

    enum CodingKeys: CodingKey { case id, time, text, audio, bars }
}

/// Keeps dictations as plain files, one folder per day, so that expiring a day means deleting a folder.
/// Use it from one queue only; just `audioURL` is safe anywhere.
public final class HistoryStore: @unchecked Sendable {
    public static let days = 30
    public static let sampleRate = 16_000.0
    static let barCount = 40

    private let root: URL
    private let files = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    /// Shared, because making one for every line took seconds for a long history.
    private let timeFormat = ISO8601DateFormatter()

    public init(root: URL) {
        self.root = root
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        timeFormat.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        encoder.dateEncodingStrategy = .custom { [timeFormat] date, encoder in
            timeFormat.timeZone = .current
            var container = encoder.singleValueContainer()
            try container.encode(timeFormat.string(from: date))
        }
        decoder.dateDecodingStrategy = .custom { [timeFormat] decoder in
            let container = try decoder.singleValueContainer()
            guard let date = timeFormat.date(from: try container.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a time")
            }
            return date
        }
    }

    /// Newest first. Lines that cannot be read, for example after a crash, are skipped.
    public func load() -> [HistoryEntry] {
        dayFolders().flatMap { day in
            lines(of: day).compactMap { entry(from: $0, day: day) }
        }.sorted { $0.time > $1.time }
    }

    /// The text is kept even if the recording cannot be saved.
    public func add(_ text: String, samples: [Int16] = [], levels: [Float] = [], at time: Date = Date()) throws -> HistoryEntry {
        var entry = HistoryEntry(id: UUID(), time: time, text: text, day: Self.day(of: time))
        let folder = root.appendingPathComponent(entry.day)
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var root = root
        try root.setResourceValues(excluded)

        if !samples.isEmpty {
            let name = "\(entry.id.uuidString).m4a"
            let url = folder.appendingPathComponent(name)
            do {
                try Self.write(samples, to: url)
                try protect(url)
                entry.audio = name
                entry.bars = Self.bars(from: levels)
            } catch {
                try? files.removeItem(at: url)
            }
        }
        do {
            try append(try encoder.encode(entry), to: list(of: entry.day))
        } catch {
            // Without its line the recording could not be seen or deleted.
            if let audio = audioURL(of: entry) { try? files.removeItem(at: audio) }
            throw error
        }
        return entry
    }

    public func change(_ entry: HistoryEntry, to text: String) throws -> HistoryEntry {
        var changed = entry
        changed.text = text
        let line = String(decoding: try encoder.encode(changed), as: UTF8.self)
        // If the list cannot be read, this must fail, not save an empty one.
        try write(readLines(of: entry.day).map { self.entry(from: $0, day: entry.day)?.id == entry.id ? line : $0 }, day: entry.day)
        return changed
    }

    public func delete(_ entry: HistoryEntry) throws {
        guard files.fileExists(atPath: list(of: entry.day).path) else { return }
        let all = try readLines(of: entry.day)
        let kept = all.filter { self.entry(from: $0, day: entry.day)?.id != entry.id }
        if kept.contains(where: { self.entry(from: $0, day: entry.day) != nil }) {
            // The recording first: if that fails, the entry is still there to try again.
            if let audio = audioURL(of: entry), files.fileExists(atPath: audio.path) { try files.removeItem(at: audio) }
            try write(kept, day: entry.day)
        } else {
            try files.removeItem(at: root.appendingPathComponent(entry.day))
        }
    }

    public func deleteAll() throws {
        try delete(dayFolders())
    }

    /// Deletes days that are more than `days` ago.
    public func deleteExpired(now: Date = Date()) throws {
        guard let limit = Calendar.current.date(byAdding: .day, value: -Self.days, to: now) else { return }
        let oldest = Self.day(of: limit)
        try delete(dayFolders().filter { $0 < oldest })
    }

    /// One that cannot be deleted does not stop the others.
    private func delete(_ days: [String]) throws {
        var failure: Error?
        for day in days {
            do { try files.removeItem(at: root.appendingPathComponent(day)) } catch { failure = error }
        }
        if let failure { throw failure }
    }

    public func audioURL(of entry: HistoryEntry) -> URL? {
        entry.audio.map { root.appendingPathComponent(entry.day).appendingPathComponent($0) }
    }

    // MARK: Files

    /// Only folders named like a day are ours to delete.
    private func dayFolders() -> [String] {
        let names = (try? files.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { $0.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil }
    }

    private func list(of day: String) -> URL { root.appendingPathComponent(day).appendingPathComponent("entries.jsonl") }

    private func lines(of day: String) -> [String] { (try? readLines(of: day)) ?? [] }

    private func readLines(of day: String) throws -> [String] {
        String(decoding: try Data(contentsOf: list(of: day)), as: UTF8.self).split(separator: "\n").map(String.init)
    }

    private func entry(from line: String, day: String) -> HistoryEntry? {
        guard var entry = try? decoder.decode(HistoryEntry.self, from: Data(line.utf8)) else { return nil }
        entry.day = day
        return entry
    }

    private func write(_ lines: [String], day: String) throws {
        let url = list(of: day)
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url, options: .atomic)
        try protect(url)
    }

    private func append(_ line: Data, to url: URL) throws {
        if !files.fileExists(atPath: url.path) {
            try Data().write(to: url)
            try protect(url)
        }
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        var addition = line + Data("\n".utf8)
        let end = try file.seekToEnd()
        if end > 0 {
            // A crash can leave half a line. Start a new one, so that only the half is lost.
            try file.seek(toOffset: end - 1)
            if try file.read(upToCount: 1) != Data("\n".utf8) { addition = Data("\n".utf8) + addition }
        }
        try file.write(contentsOf: addition)
    }

    private func protect(_ url: URL) throws {
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func write(_ samples: [Int16], to url: URL) throws {
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate,
                                       AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(samples.count))
        else { throw EngineError(message: "Not enough memory for the recording") }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.int16ChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try file.write(from: buffer)
    }

    static func bars(from levels: [Float]) -> [Float] {
        guard !levels.isEmpty else { return [] }
        return (0..<barCount).map { bar in
            let start = bar * levels.count / barCount
            let end = max((bar + 1) * levels.count / barCount, start + 1)
            return (levels[start..<end].max()! * 100).rounded() / 100
        }
    }

    // MARK: Dates

    static func day(of time: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: time)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}
