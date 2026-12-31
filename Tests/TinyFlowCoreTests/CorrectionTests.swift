import XCTest
@testable import TinyFlowCore

final class CorrectionTests: XCTestCase {
    /// Like a real spelling dictionary, it knows some names, with their capital only.
    private let spelling: Set = ["vessel", "pie", "torch", "fast", "quick", "the", "railway", "next", "week", "my", "friend", "let", "us",
                                 "do", "not", "he", "she", "use", "telephone", "berry", "will", "Monday", "Postgres", "Terraform", "Barry"]

    private func lessons(_ old: String, _ new: String) -> [String] {
        Correction.all(from: old, to: new).compactMap { correction in
            switch correction.lesson(isSpelledRight: { spelling.contains($0) || spelling.contains($0.lowercased()) && $0 != $0.lowercased() }) {
            case .replace: "\(correction.heard) => \(correction.wanted)"
            case .listen: correction.wanted
            case .nothing: nil
            }
        }
    }

    private func found(_ old: String, _ new: String) -> [String] {
        Correction.all(from: old, to: new).map { "\($0.heard) => \($0.wanted)" }
    }

    func testMisheardWordsAreFound() {
        XCTAssertEqual(found("Check the postguzz migration.", "Check the Postgres migration."), ["postguzz => Postgres"])
        XCTAssertEqual(found("I use pie torch, and Redis", "I use PyTorch, and Redis"), ["pie torch => PyTorch"])
        XCTAssertEqual(found("open nextjs and versel now", "open Next.js and Vercel now"), ["nextjs => Next.js", "versel => Vercel"])
        XCTAssertEqual(found("Postguzz here, postguzz there", "Postgres here, Postgres there"), ["postguzz => Postgres"])
    }

    func testOrdinaryEditsAreNotLearned() {
        XCTAssertEqual(found("run the test", "run the tests"), [])
        XCTAssertEqual(found("he walked home", "he walk home"), [])
        XCTAssertEqual(found("Hello there", "Hello, there!"), [])
        XCTAssertEqual(found("send it now", "send it"), [])
        XCTAssertEqual(found("send it", "please send it"), [])
        XCTAssertEqual(found("we could maybe look at that later on", "the plan is ready for review by everyone today"), [])
    }

    func testOrdinaryWordsAreNeverReplaced() {
        XCTAssertEqual(lessons("check postguzz now", "check Postgres now"), ["postguzz => Postgres"])
        XCTAssertEqual(lessons("with pie torch", "with PyTorch"), ["pie torch => PyTorch"])
        XCTAssertEqual(lessons("on vessel", "on Vercel"), ["Vercel"])
        XCTAssertEqual(lessons("on vessel", "on V.js"), [], "it cannot be listened for either")
        XCTAssertEqual(lessons("run telephone", "run Terraform"), ["Terraform"], "a name the spelling dictionary knows")
        XCTAssertEqual(lessons("the postgres table", "the Postgres table"), ["Postgres"])
        XCTAssertEqual(lessons("a barry pie", "a berry pie"), [], "barry could be Barry")
        XCTAssertEqual(lessons("use versel", "Use Vercel"), ["versel => Vercel"])
        XCTAssertEqual(lessons("Pie torch is fast", "PyTorch is fast"), ["pie torch => PyTorch"], "also at the start")
        XCTAssertEqual(lessons("use vercel", "use Terraform"), ["Terraform"], "another word, not a misheard one")
    }

    func testRewritesTeachNothing() {
        for (old, new) in [("quick", "fast"), ("see you next week", "see you Monday"), ("ask my friend", "ask Priya"), ("let us go", "let's go"),
                           ("Let us go", "Let's go"), ("I do not know", "I Don't know"), ("the plan", "The plan"), ("so he said", "so. She said"),
                           ("he said", "She said"), ("on railway", "on Railway"), ("next the week my", "Kubernetes"),
                           ("a => b", "a -> b"), ("#versel", "Vercel")] {
            XCTAssertEqual(lessons(old, new), [], "\(old) / \(new)")
        }
    }

    func testDictionaryGetsTheLesson() {
        let old = "# mine\nTypeScript\nPostGuzz => Postgre\n\n"
        let new = Correction(heard: "postguzz", wanted: "Postgres").adding(.replace, to: old)
        XCTAssertEqual(new, "# mine\nTypeScript\nPostgres\npostguzz => Postgres\n")
        let windows = Correction(heard: "postguzz", wanted: "Postgres").adding(.replace, to: "kubectl\r\npostguzz => Postgre\r\nDarjeeling")
        XCTAssertEqual(windows, "kubectl\nDarjeeling\nPostgres\npostguzz => Postgres\n", "Windows line ends lose nothing")
        XCTAssertEqual(WordList(parsing: new).polish("the postguzz table"), "the Postgres table")
        XCTAssertEqual(Correction(heard: "postguzz", wanted: "Postgres").adding(.replace, to: new), new, "learning twice changes nothing")
        XCTAssertEqual(Correction(heard: "vessel", wanted: "Vercel").adding(.listen, to: ""), "Vercel\n")
        XCTAssertEqual(Correction(heard: "next js", wanted: "Next.js").adding(.replace, to: ""), "next js => Next.js\n")
    }
}
