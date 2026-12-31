import AppKit
import XCTest
@testable import TinyFlow
@testable import TinyFlowCore

@MainActor
final class MainWindowTests: XCTestCase {
    func testWindowButtonsWorkAndTheWindowSurvivesClosing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tinyflow-window-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try HistoryStore(root: folder).add("silence", samples: [Int16](repeating: 0, count: 160_000), levels: [0])
        let entry = try XCTUnwrap(HistoryStore(root: folder).load().first)
        let history = History(folder: folder)
        let main = MainWindow(settings: Settings(), permissions: Permissions(), history: history)
        let window = main.window
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            XCTAssertEqual(window.standardWindowButton(button)?.isEnabled, true)
        }
        window.layoutIfNeeded()
        XCTAssertEqual(window.contentView?.frame.size, NSSize(width: 500, height: 680))
        window.setContentSize(NSSize(width: 500, height: 900))
        window.layoutIfNeeded()
        XCTAssertEqual(window.contentView?.frame.size, NSSize(width: 500, height: 900))
        XCTAssertGreaterThan(window.contentMaxSize.height, 5_000, "the user can make it taller")
        history.togglePlaying(entry)
        XCTAssertEqual(history.playing, entry.id)
        NSApplication.shared.setActivationPolicy(.regular)
        window.close()
        XCTAssertNil(history.playing, "nothing plays on without a window")
        XCTAssertEqual(NSApp.activationPolicy(), .accessory, "out of the Dock and Cmd+Tab again")
        XCTAssertNotNil(window.contentView, "it can be opened again")
        XCTAssertFalse(AppDelegate().applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }
}
