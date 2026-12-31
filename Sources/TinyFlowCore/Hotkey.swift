import CoreGraphics

public enum Hotkey: String, CaseIterable, Sendable {
    case fn, rightOption, rightCommand, rightControl

    public var title: String {
        switch self {
        case .fn: "Fn (Globe)"
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        case .rightControl: "Right Control"
        }
    }

    /// 179 is what some Apple Silicon keyboards report for the Globe key.
    var keyCodes: Set<Int64> {
        switch self {
        case .fn: [63, 179]
        case .rightOption: [61]
        case .rightCommand: [54]
        case .rightControl: [62]
        }
    }

    /// The bit that says this physical key is down (left and right modifiers have separate bits).
    var downMask: UInt64 {
        switch self {
        case .fn: CGEventFlags.maskSecondaryFn.rawValue
        case .rightOption: 0x40
        case .rightCommand: 0x10
        case .rightControl: 0x2000
        }
    }

    /// The same for the left key of the same kind.
    var leftMask: UInt64 {
        switch self {
        case .fn: 0
        case .rightOption: 0x20
        case .rightCommand: 0x08
        case .rightControl: 0x01
        }
    }

    var ownFlag: CGEventFlags {
        switch self {
        case .fn: .maskSecondaryFn
        case .rightOption: .maskAlternate
        case .rightCommand: .maskCommand
        case .rightControl: .maskControl
        }
    }
}

/// Decides what each keyboard event means for dictation, and whether macOS should still see it.
///
/// Hold the key to talk and release to insert. Double-tap it, or press Space while holding it, to go hands-free;
/// then the next press inserts. Escape cancels.
public struct HotkeyMachine {
    public enum Action: Equatable { case none, start, startHandsFree, goHandsFree, finish, cancel }
    public struct Decision: Equatable {
        public var action: Action
        public var swallow: Bool
        public init(_ action: Action, swallow: Bool) { self.action = action; self.swallow = swallow }
    }

    private enum Mode { case idle, holding, handsFree }
    static let tapLength = 0.3
    static let doubleTapGap = 0.4
    private static let space: Int64 = 49, escape: Int64 = 53, globe: Int64 = 179

    public let hotkey: Hotkey
    private var mode = Mode.idle
    private var isDown = false
    private var swallowedPress = false
    private var sawFlag = false
    private var pressedAt = -Double.infinity
    private var tappedAt = -Double.infinity

    public init(hotkey: Hotkey) { self.hotkey = hotkey }

    /// The same dictation, with another key.
    public func using(_ hotkey: Hotkey) -> HotkeyMachine {
        var machine = HotkeyMachine(hotkey: hotkey)
        machine.mode = mode == .idle ? .idle : .handsFree
        return machine
    }

    public mutating func flagsChanged(keyCode: Int64, flags: CGEventFlags, at time: Double) -> Decision {
        guard hotkey.keyCodes.contains(keyCode) else {
            // Another modifier joined in, so this is a normal shortcut such as Fn+Shift.
            return Decision(cancelHold(), swallow: false)
        }
        let nowDown = flags.rawValue & hotkey.downMask != 0
        if nowDown, isDown, mode == .holding, time - pressedAt > 1 {
            // Pressed again without a release: the release was missed, so this press ends the dictation.
            mode = .idle
            return Decision(.finish, swallow: true)
        }
        guard nowDown != isDown else {
            // The dictation can end by itself while the key is down. macOS did not see the press, so it must not see this.
            defer { if !nowDown { swallowedPress = false } }
            return Decision(.none, swallow: !nowDown && swallowedPress)
        }
        isDown = nowDown
        sawFlag = false
        return nowDown ? press(flags: flags, at: time) : release(at: time)
    }

    private mutating func press(flags: CGEventFlags, at time: Double) -> Decision {
        let others = CGEventFlags([.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn])
            .subtracting(hotkey.ownFlag)
        swallowedPress = flags.isDisjoint(with: others) && flags.rawValue & hotkey.leftMask == 0
        guard swallowedPress else { return Decision(.none, swallow: false) }
        pressedAt = time
        if mode == .handsFree {
            mode = .idle
            return Decision(.finish, swallow: true)
        }
        let isSecondTap = time - tappedAt < Self.doubleTapGap
        tappedAt = -.infinity
        mode = isSecondTap ? .handsFree : .holding
        return Decision(isSecondTap ? .startHandsFree : .start, swallow: true)
    }

    private mutating func release(at time: Double) -> Decision {
        guard mode == .holding else { return Decision(.none, swallow: swallowedPress) }
        mode = .idle
        guard time - pressedAt < Self.tapLength else { return Decision(.finish, swallow: true) }
        tappedAt = time
        return Decision(.cancel, swallow: true)
    }

    public mutating func keyDown(keyCode: Int64) -> Decision {
        // The Globe key can also arrive as an ordinary key press, which opens the emoji picker.
        if hotkey == .fn, keyCode == Self.globe { return Decision(.none, swallow: true) }
        if keyCode == Self.space, isDown, swallowedPress {
            guard mode == .holding else { return Decision(.none, swallow: true) }
            mode = .handsFree
            return Decision(.goHandsFree, swallow: true)
        }
        if keyCode == Self.escape, mode != .idle {
            mode = .idle
            return Decision(.cancel, swallow: true)
        }
        return Decision(cancelHold(), swallow: false)
    }

    /// Typing or another modifier during a hold means it was a shortcut. Hands-free dictation carries on.
    private mutating func cancelHold() -> Action {
        guard mode == .holding else { return .none }
        mode = .idle
        return .cancel
    }

    /// macOS dropped our listener for a moment, so a key release may have been missed.
    public mutating func listenerWasInterrupted() -> Action {
        isDown = false
        guard mode == .holding else { return .none }
        mode = .idle
        return .finish
    }

    /// The listener is gone for good, so no key can end the dictation any more.
    public mutating func listenerWasLost() -> Action {
        defer { setHandsFree(false) }
        return mode == .idle ? .none : .finish
    }

    /// Call at the start and now and then with the modifiers that are down. A password field or the lock screen can hide the release,
    /// and the microphone must not stay on. It counts only if this key showed up in them earlier in the same press.
    public mutating func check(modifiersDown: CGEventFlags) -> Action {
        guard isDown else { return .none }
        if modifiersDown.contains(hotkey.ownFlag) {
            sawFlag = true
            return .none
        }
        return sawFlag ? listenerWasInterrupted() : .none
    }

    /// Keeps the key in step when dictation is started or ended from the bar.
    public mutating func setHandsFree(_ on: Bool) {
        mode = on ? .handsFree : .idle
        // The release may never come, for example behind the lock screen, and the next press must count.
        if !on { isDown = false }
    }
}
