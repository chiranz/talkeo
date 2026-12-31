import AppKit
@preconcurrency import CoreFoundation
import TinyFlowCore

/// Watches the dictation key everywhere, and hides it from macOS so Fn does not open the emoji picker.
///
/// Every keystroke on the Mac passes through here, so it has its own thread: a busy app never delays typing.
/// The callbacks run on the main thread.
final class KeyListener: @unchecked Sendable {
    var onAction: @MainActor (HotkeyMachine.Action) -> Void = { _ in }
    var onPasteLast: @MainActor () -> Void = {}

    private let lock = NSLock()
    private var machine: HotkeyMachine
    private var tap: CFMachPort?
    private var vKey = Inserter.usualVKey

    init(hotkey: Hotkey) { machine = HotkeyMachine(hotkey: hotkey) }

    func use(_ hotkey: Hotkey) { lock.withLock { machine = machine.using(hotkey) } }
    func setHandsFree(_ on: Bool) { lock.withLock { machine.setHandsFree(on) } }

    /// Call regularly: the Accessibility permission can come and go while the app runs.
    @MainActor func update(isAllowed: Bool) {
        // The user can switch layouts at any time.
        let vKey = Inserter.currentVKey()
        let modifiers = CGEventSource.flagsState(.hidSystemState)
        let missed = lock.withLock {
            self.vKey = vKey
            return tap != nil && !isAllowed ? machine.listenerWasLost() : machine.check(modifiersDown: modifiers)
        }
        if missed != .none { onAction(missed) }
        if !isAllowed {
            if let tap { CFMachPortInvalidate(tap) }
            tap = nil
        } else if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
        } else {
            start()
        }
    }

    @MainActor private func start() {
        let events: [CGEventType] = [.flagsChanged, .keyDown]
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: events.reduce(0) { $0 | 1 << $1.rawValue },
            callback: { _, type, event, context in
                let listener = Unmanaged<KeyListener>.fromOpaque(context!).takeUnretainedValue()
                return listener.shouldSwallow(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun() // Returns once the tap is invalidated.
        }
        thread.name = "tinyflow.keys"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func shouldSwallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if event.getIntegerValueField(.eventSourceUserData) == Inserter.eventMarker { return false }
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let decision: HotkeyMachine.Decision
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            decision = lock.withLock { .init(machine.listenerWasInterrupted(), swallow: false) }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.update(isAllowed: Permissions.controlsAllApps()) } }
        case .flagsChanged:
            let now = ProcessInfo.processInfo.systemUptime
            decision = lock.withLock {
                let decision = machine.flagsChanged(keyCode: keyCode, flags: event.flags, at: now)
                if decision.action == .start { _ = machine.check(modifiersDown: CGEventSource.flagsState(.hidSystemState)) }
                return decision
            }
        case .keyDown:
            let modifiers = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
            if keyCode == lock.withLock({ vKey }), modifiers == [.maskCommand, .maskControl] {
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    DispatchQueue.main.async { MainActor.assumeIsolated { self.onPasteLast() } }
                }
                return true
            }
            decision = lock.withLock { machine.keyDown(keyCode: keyCode) }
        default:
            return false
        }
        if decision.action != .none {
            DispatchQueue.main.async { MainActor.assumeIsolated { self.onAction(decision.action) } }
        }
        return decision.swallow
    }
}
