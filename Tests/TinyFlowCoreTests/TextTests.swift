import AppKit
import AVFoundation
import XCTest
@testable import TinyFlowCore

final class TextTests: XCTestCase {
    func testDictionary() {
        let list = WordList(parsing: "# note\nDarjeeling\n\nnext js => Next.js\npostguzz=>Postgres\n")
        XCTAssertEqual(list.hints, ["Darjeeling"])
        XCTAssertEqual(list.polish("Open the Next  JS app, check Postguzz."), "Open the Next.js app, check Postgres.")
        XCTAssertEqual(list.polish("context jsx"), "context jsx", "only whole words are replaced")
    }

    func testRulesDoNotChangeEachOthersText() {
        let list = WordList(parsing: "next js => Next.js\njs => JavaScript\nc plus plus => C++\nc => C++\ngpt four => GPT-4\ngpt => GPT-4")
        XCTAssertEqual(list.polish("the next js app in js"), "the Next.js app in JavaScript")
        XCTAssertEqual(list.polish("c plus plus and gpt four"), "C++ and GPT-4")
        XCTAssertEqual(list.polish("gpt fourteen"), "GPT-4 fourteen", "the shorter rule still counts")
        XCTAssertEqual(list.polish("👩‍💻 नेपाली next js é js"), "👩‍💻 नेपाली Next.js é JavaScript")
    }

    func testApostrophesCanBeStraightOrCurly() {
        XCTAssertEqual(WordList(parsing: "cloud’s => Claude's").polish("cloud's idea"), "Claude's idea")
        XCTAssertEqual(WordList(parsing: "cloud's => Claude's").polish("cloud’s idea"), "Claude's idea")
    }

    func testReplacementTextIsLiteral() {
        XCTAssertEqual(WordList(parsing: "price => $1\\2").polish("the price"), "the $1\\2")
    }

    func testUnfinishedSentenceDotsAreRemoved() {
        XCTAssertEqual(WordList(parsing: "").polish(" send the notes... "), "send the notes")
        XCTAssertEqual(WordList(parsing: "").polish("Done."), "Done.")
    }

    func testTranscriptReplacesPartialWords() throws {
        var transcript = Transcript()
        func feed(_ json: String) throws {
            transcript.apply(try JSONDecoder().decode([Transcript.Event].self, from: Data(json.utf8)))
        }
        try feed(#"[{"type":"partial","open":[{"text":"Helo"}],"tail":[{"text":"wor"}]}]"#)
        XCTAssertEqual(transcript.text, "Helo wor")
        try feed(#"[{"type":"commit","words":[{"text":"Hello"},{"text":","  ,"join":true}]},{"type":"partial","open":[{"text":"world"}],"tail":[]},{"type":"eou","at":1,"p":0.9}]"#)
        XCTAssertEqual(transcript.text, "Hello, world")
    }

    @MainActor func testClipboardComesBack() {
        let board = NSPasteboard(name: .init("tinyflow.tests.\(UUID())"))
        defer { board.releaseGlobally() }
        let html = NSPasteboardItem()
        html.setString("mine", forType: .string)
        html.setString("<b>mine</b>", forType: .html)
        board.clearContents(); board.writeObjects([html])
        let swap = ClipboardSwap(pasteboard: board)
        swap.put("one"); swap.put("two")
        XCTAssertEqual(board.string(forType: .string), "two")
        swap.restore()
        XCTAssertEqual(board.string(forType: .string), "mine")
        XCTAssertEqual(board.string(forType: .html), "<b>mine</b>")
        swap.put("three")
        board.clearContents(); board.setString("newer copy", forType: .string)
        swap.restore()
        XCTAssertEqual(board.string(forType: .string), "newer copy")
    }

    @MainActor func testUnreadableClipboardIsNotWiped() {
        final class Silent: NSObject, NSPasteboardItemDataProvider {
            func pasteboard(_ board: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {}
        }
        let board = NSPasteboard(name: .init("tinyflow.tests.\(UUID())"))
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem(), provider = Silent()
        item.setDataProvider(provider, forTypes: [.string])
        board.clearContents(); board.writeObjects([item])
        let swap = ClipboardSwap(pasteboard: board)
        swap.put("dictated")
        swap.restore()
        XCTAssertEqual(board.string(forType: .string), "dictated")
    }

    func testMissingModelIsAnErrorNotACrash() {
        XCTAssertThrowsError(try SpeechEngine(modelsDirectory: URL(fileURLWithPath: "/nonexistent")))
    }

    func testSilenceGivesNoText() throws {
        let session = try SpeechEngine(modelsDirectory: Self.models).makeSession(hints: ["TypeScript", "Darjeeling"])
        for _ in 0..<20 { _ = try session.push([Float](repeating: 0, count: 1600)) }
        XCTAssertEqual(try session.finish(), "")
    }

    private static let models = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Vendor/Models")

    /// Runs the real model on a recorded sentence, fed in small pieces like the microphone does.
    func testRealSpeech() throws {
        let engine = try SpeechEngine(modelsDirectory: Self.models)
        let file = try AVAudioFile(forReading: Bundle.module.url(forResource: "Fixtures/dictation", withExtension: "wav")!)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        let list = WordList(parsing: "TypeScript\nnext js => Next.js\npostguzz => Postgres")
        let session = try engine.makeSession(hints: list.hints)
        for start in stride(from: 0, to: samples.count, by: 1600) {
            _ = try session.push(Array(samples[start..<min(start + 1600, samples.count)]))
        }
        let released = Date()
        let text = list.polish(try session.finish())
        print("transcript: \(text)\nwait after release: \(Int(Date().timeIntervalSince(released) * 1000)) ms")
        for phrase in ["Open the pull request for the Next.js app", "TypeScript build", "ask Claude to review the API route."] {
            XCTAssertTrue(text.contains(phrase), "missing: \(phrase)")
        }
    }

    /// The engine only listens for 32 words, so a long dictionary must not crowd out the newest ones.
    func testNewestWordIsHeardWithALongDictionary() throws {
        let others = """
        Podman Phoenix Kafka Svelte Kibana Django Elixir Webpack Hadoop GraphQL
        Rails Tailwind Postgres MongoDB Ollama Terraform Ansible Cloudflare Airflow Vercel
        Tenzing Pytorch RabbitMQ Snowflake Elasticsearch FastAPI Grafana MySQL Jenkins Flask
        SQLite Cassandra Kubernetes Prometheus Erlang JavaScript Zustand Logstash Docker Nginx
        Kalimpong Laravel Symfony Supabase Prisma Anthropic Databricks Sinatra Redis
        """.split(whereSeparator: \.isWhitespace).map(String.init)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tinyflow-\(UUID()).wav")
        defer { try? FileManager.default.removeItem(at: file) }
        let say = try Process.run(URL(fileURLWithPath: "/usr/bin/say"), arguments: [
            "-v", "Daniel", "-o", file.path, "--data-format=LEI16@16000", "The train to Siliguri leaves at nine."])
        say.waitUntilExit()
        let audio = try? AVAudioFile(forReading: file)
        guard say.terminationStatus == 0, let audio, audio.length > 16_000 else { throw XCTSkip("this Mac lacks the voice") }
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)))
        try audio.read(into: buffer)
        let session = try SpeechEngine(modelsDirectory: Self.models).makeSession(hints: others + ["Siliguri"])
        _ = try session.push(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
        let text = try session.finish()
        XCTAssertTrue(text.contains("Siliguri"), text)
    }
}
