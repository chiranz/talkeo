import AppKit
import XCTest
@testable import TinyFlow

@MainActor
final class MainWindowTests: XCTestCase {
    func testWindowButtonsWorkAndTheWindowSurvivesClosing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tinyflow-window-\(UUID())")
        let main = MainWindow(settings: Settings(), permissions: Permissions(), history: History(folder: folder))
        let window = main.window
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            XCTAssertEqual(window.standardWindowButton(button)?.isEnabled, true)
        }
        window.layoutIfNeeded()
        XCTAssertEqual(window.contentView?.frame.size, NSSize(width: 500, height: 680))
        window.setContentSize(NSSize(width: 500, height: 900))
        window.layoutIfNeeded()
        XCTAssertEqual(window.contentView?.frame.size, NSSize(width: 500, height: 900), "it can be made taller")
        NSApplication.shared.setActivationPolicy(.regular)
        window.close()
        XCTAssertEqual(NSApp.activationPolicy(), .accessory, "out of the Dock and Cmd+Tab again")
        XCTAssertNotNil(window.contentView, "it can be opened again")
        XCTAssertFalse(AppDelegate().applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }
}
