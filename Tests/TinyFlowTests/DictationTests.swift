import Carbon
import XCTest
@testable import TinyFlow
@testable import TinyFlowCore

@MainActor
final class DictationTests: XCTestCase {
    func testWhatMayBeAPasswordIsNotRemembered() {
        XCTAssertTrue(Dictation.mayRemember(startedInPasswordField: false, isKeyboardProtected: false, .pasted))
        XCTAssertTrue(Dictation.mayRemember(startedInPasswordField: false, isKeyboardProtected: false, .copied))
        XCTAssertFalse(Dictation.mayRemember(startedInPasswordField: true, isKeyboardProtected: false, .pasted))
        XCTAssertFalse(Dictation.mayRemember(startedInPasswordField: false, isKeyboardProtected: true, .pasted))
        XCTAssertFalse(Dictation.mayRemember(startedInPasswordField: false, isKeyboardProtected: false, .passwordField))
    }

    func testPasteKeyFollowsTheKeyboardLayout() throws {
        for (layout, key) in [("US", 9), ("Dvorak", 47), ("DVORAK-QWERTYCMD", 9), ("Russian", 9)] as [(String, Int64)] {
            let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(layout)"] as CFDictionary
            let found = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
            XCTAssertEqual(Inserter.vKey(in: try XCTUnwrap(found?.first, layout)), key, layout)
        }
    }

    private func settings() throws -> Settings {
        let name = "tinyflow.tests.\(UUID())"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return Settings(defaults: try XCTUnwrap(UserDefaults(suiteName: name)))
    }

    private let vercel = Correction(heard: "versel", wanted: "Vercel"), postgres = Correction(heard: "postguzz", wanted: "Postgres")

    func testAnsweringTwiceIsHarmless() throws {
        let fix = WordFix(), settings = try settings()
        settings.dictionary = "mine\n"
        fix.ask(about: [vercel, postgres]) { _ in .replace }
        fix.answer(vercel, .replace, settings: settings)
        fix.answer(vercel, .replace, settings: settings)
        XCTAssertEqual(fix.corrections, [postgres], "a double click does not answer the next question")
        fix.answer(postgres, nil, settings: settings)
        fix.answer(postgres, nil, settings: settings)
        XCTAssertEqual(settings.dictionary, "mine\nVercel\nversel => Vercel\n")
        XCTAssertEqual(fix.learned?.previousDictionary, "mine\n")
    }

    func testUndoKeepsWhatWasTypedInBetween() throws {
        let fix = WordFix(), settings = try settings()
        settings.dictionary = "mine\n"
        fix.ask(about: [vercel, postgres]) { _ in .replace }
        fix.answer(vercel, .replace, settings: settings)
        settings.dictionary += "typed\n"
        let typed = settings.dictionary
        fix.answer(postgres, .replace, settings: settings)
        XCTAssertEqual(fix.learned?.previousDictionary, typed)
    }
}
