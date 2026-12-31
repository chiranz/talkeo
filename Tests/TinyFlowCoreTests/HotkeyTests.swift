import CoreGraphics
import XCTest
@testable import TinyFlowCore

final class HotkeyTests: XCTestCase {
    typealias Decision = HotkeyMachine.Decision
    var machine = HotkeyMachine(hotkey: .fn)

    func fn(_ down: Bool, _ time: Double, extra: CGEventFlags = []) -> Decision {
        machine.flagsChanged(keyCode: 63, flags: down ? extra.union(.maskSecondaryFn) : extra, at: time)
    }

    func testHoldAndRelease() {
        XCTAssertEqual(fn(true, 0), Decision(.start, swallow: true))
        XCTAssertEqual(fn(false, 2), Decision(.finish, swallow: true))
    }

    func testSingleTapInsertsNothing() {
        _ = fn(true, 0)
        XCTAssertEqual(fn(false, 0.1), Decision(.cancel, swallow: true))
        XCTAssertEqual(fn(true, 5).action, .start)
    }

    func testDoubleTapGoesHandsFreeUntilNextPress() {
        _ = fn(true, 0); _ = fn(false, 0.1)
        XCTAssertEqual(fn(true, 0.3), Decision(.startHandsFree, swallow: true))
        XCTAssertEqual(fn(false, 0.4), Decision(.none, swallow: true))
        XCTAssertEqual(machine.keyDown(keyCode: 0), Decision(.none, swallow: false), "typing must keep working")
        XCTAssertEqual(fn(true, 9), Decision(.finish, swallow: true))
        XCTAssertEqual(fn(false, 9.1), Decision(.none, swallow: true))
        XCTAssertEqual(fn(true, 9.2).action, .start, "the finishing press is not half of a double tap")
    }

    func testSpaceWhileHoldingTogglesHandsFree() {
        _ = fn(true, 0)
        XCTAssertEqual(machine.keyDown(keyCode: 49), Decision(.goHandsFree, swallow: true))
        XCTAssertEqual(fn(false, 1).action, .none)
        XCTAssertEqual(fn(true, 5).action, .finish)
        XCTAssertEqual(machine.keyDown(keyCode: 49), Decision(.none, swallow: true), "Fn+Space must not type a space")
    }

    func testFnShortcutsStillWork() {
        _ = fn(true, 0)
        XCTAssertEqual(machine.keyDown(keyCode: 51), Decision(.cancel, swallow: false), "Fn+Delete")
        XCTAssertEqual(fn(false, 1).action, .none)
        XCTAssertEqual(fn(true, 2, extra: .maskCommand), Decision(.none, swallow: false), "Cmd+Fn")
    }

    func testEscapeCancelsOnlyWhileDictating() {
        XCTAssertEqual(machine.keyDown(keyCode: 53), Decision(.none, swallow: false))
        _ = fn(true, 0)
        XCTAssertEqual(machine.keyDown(keyCode: 53), Decision(.cancel, swallow: true))
        XCTAssertEqual(fn(false, 1).action, .none)
    }

    func testMissedReleaseEndsAHold() {
        _ = fn(true, 0)
        XCTAssertEqual(machine.listenerWasInterrupted(), .finish)
        XCTAssertEqual(fn(true, 3).action, .start)
    }

    func testPressAfterMissedReleaseEndsTheDictation() {
        _ = fn(true, 0)
        XCTAssertEqual(fn(true, 60), Decision(.finish, swallow: true))
        XCTAssertEqual(fn(false, 60.1).action, .none)
        XCTAssertEqual(fn(true, 61).action, .start)
    }

    func testPressAfterLockingWithTheKeyDownCounts() {
        _ = fn(true, 0)
        machine.setHandsFree(false) // what locking the screen does
        XCTAssertEqual(machine.keyDown(keyCode: 49), Decision(.none, swallow: false), "Space must type")
        XCTAssertEqual(fn(false, 1), Decision(.none, swallow: true), "macOS did not see the press either")
        XCTAssertEqual(fn(false, 1), Decision(.none, swallow: false))
        _ = fn(true, 5)
        machine.setHandsFree(false)
        XCTAssertEqual(fn(true, 60), Decision(.start, swallow: true))
        XCTAssertEqual(fn(false, 62), Decision(.finish, swallow: true))
    }

    func testHiddenReleaseIsNoticedLater() {
        _ = fn(true, 0)
        XCTAssertEqual(machine.check(modifiersDown: .maskSecondaryFn), .none)
        XCTAssertEqual(machine.check(modifiersDown: []), .finish)
        XCTAssertEqual(machine.check(modifiersDown: []), .none)
        XCTAssertEqual(fn(true, 5).action, .start)
        XCTAssertEqual(machine.check(modifiersDown: []), .none, "a keyboard that does not report the key is left alone")
        XCTAssertEqual(fn(false, 7).action, .finish)
    }

    func testLosingTheListenerEndsEveryDictation() {
        XCTAssertEqual(machine.listenerWasLost(), .none)
        _ = fn(true, 0)
        XCTAssertEqual(machine.listenerWasLost(), .finish)
        machine.setHandsFree(true)
        XCTAssertEqual(machine.listenerWasLost(), .finish)
        XCTAssertEqual(machine.listenerWasLost(), .none)
    }

    func testChangingTheKeyKeepsHandsFreeGoing() {
        machine.setHandsFree(true)
        machine = machine.using(.rightOption)
        let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x40)
        XCTAssertEqual(machine.flagsChanged(keyCode: 61, flags: down, at: 9).action, .finish)
    }

    func testBothCommandKeysAreAShortcut() {
        machine = HotkeyMachine(hotkey: .rightCommand)
        let both = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x18)
        XCTAssertEqual(machine.flagsChanged(keyCode: 54, flags: both, at: 0), Decision(.none, swallow: false))
    }

    func testTwoSlowTapsAreNotADoubleTap() {
        _ = fn(true, 0); _ = fn(false, 0.1)
        XCTAssertEqual(fn(true, 0.6).action, .start)
    }

    func testLeftOptionDoesNotTriggerRightOption() {
        machine = HotkeyMachine(hotkey: .rightOption)
        XCTAssertEqual(machine.flagsChanged(keyCode: 58, flags: [.maskAlternate], at: 0).action, .none)
        let right = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x40)
        XCTAssertEqual(machine.flagsChanged(keyCode: 61, flags: right, at: 1).action, .start)
    }
}
