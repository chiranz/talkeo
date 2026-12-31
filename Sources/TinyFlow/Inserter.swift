import AppKit
import Carbon
import TinyFlowCore

/// Puts text where the cursor is. Pasting is the one method that works in terminals, browsers and native apps alike.
@MainActor
final class Inserter {
    enum Outcome { case pasted, copied, passwordField }

    nonisolated static let usualVKey: Int64 = 9
    /// Stamped on our own Cmd+V so the key listener does not mistake it for the user typing.
    nonisolated static let eventMarker: Int64 = 0x54_46_4C_57
    /// Slow apps read the clipboard late, so it is given back after a moment rather than at once.
    private static let restoreDelay: TimeInterval = 1

    /// Controls that can hold focus but never take text. Anything unknown is pasted into:
    /// many apps, terminals among them, describe their text areas poorly.
    private static let notText: Set<String> = [
        kAXButtonRole, kAXImageRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole,
        kAXMenuButtonRole, kAXSliderRole, kAXListRole, kAXOutlineRole, kAXBrowserRole,
    ]
    private static let text: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    private let clipboard = ClipboardSwap()
    private var restore: DispatchWorkItem?
    private var lastPaste: (app: pid_t, time: TimeInterval)?

    func insert(_ text: String) -> Outcome {
        let focus = Self.focusedElement()
        if let focus, Self.isPasswordField(focus) { return .passwordField }
        let role = focus.flatMap { Self.attribute(kAXRoleAttribute, of: $0) as? String }
        // The Finder and our own history list would swallow a paste without a trace.
        let needsTextField = ["com.apple.finder", Bundle.main.bundleIdentifier]
            .contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        if role.map(Self.notText.contains) == true || (needsTextField && role.map(Self.text.contains) != true) {
            copy(text)
            return .copied
        }
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let needsSpace = characterBefore(focus).map(Self.endsWord) ?? continuesLastPaste(in: app)
        paste(needsSpace ? " " + text : text)
        lastPaste = (app, ProcessInfo.processInfo.systemUptime)
        return .pasted
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func paste(_ text: String) {
        restore?.cancel()
        clipboard.put(text)
        let source = CGEventSource(stateID: .privateState)
        let vKey = CGKeyCode(Self.currentVKey())
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: Self.eventMarker)
            event?.post(tap: .cgSessionEventTap)
        }
        let work = DispatchWorkItem { [clipboard] in clipboard.restore() }
        restore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.restoreDelay, execute: work)
    }

    /// The key that means V together with Cmd. It is elsewhere on layouts such as Dvorak.
    static func currentVKey() -> Int64 {
        guard let layout = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return usualVKey }
        return vKey(in: layout)
    }

    static func vKey(in layout: TISInputSource) -> Int64 {
        guard let property = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData) else { return usualVKey }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        let command = UInt32(cmdKey >> 8) & 0xFF
        return data.withUnsafeBytes { bytes in
            let keys = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            func isV(_ key: Int64) -> Bool {
                var deadKeys: UInt32 = 0, length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(keys, UInt16(key), UInt16(kUCKeyActionDown), command, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, 4, &length, &characters)
                return status == noErr && length == 1 && characters[0] == 0x76
            }
            return isV(usualVKey) ? usualVKey : (0..<128).first(where: isV) ?? usualVKey
        }
    }

    /// Runs once Ctrl, Cmd and the rest are up, so they do not mix with the paste. Gives up waiting after a second.
    func whenKeysAreReleased(tries: Int = 20, _ action: @escaping @MainActor () -> Void) {
        let held = CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        if held.isEmpty || tries == 0 { return action() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.whenKeysAreReleased(tries: tries - 1, action)
        }
    }

    // MARK: Looking at the focused field

    /// An app has asked macOS to hide the keyboard from others, as many terminals do for passwords.
    nonisolated static var isKeyboardProtected: Bool { IsSecureEventInputEnabled() }

    nonisolated static func isEnteringPassword() -> Bool {
        isKeyboardProtected || focusedElement().map(isPasswordField) == true
    }

    nonisolated private static func isPasswordField(_ element: AXUIElement) -> Bool {
        attribute(kAXSubroleAttribute, of: element) as? String == kAXSecureTextFieldSubrole
    }

    nonisolated private static func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        guard let value = attribute(kAXFocusedUIElementAttribute, of: system),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.2)
        return element
    }

    nonisolated private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// The one character before the cursor, an empty string at the very start, or nil if the app does not say.
    /// Used so that two dictations in a row do not run together.
    private func characterBefore(_ element: AXUIElement?) -> String? {
        guard let element, let selection = Self.attribute(kAXSelectedTextRangeAttribute, of: element),
              CFGetTypeID(selection) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue, .cfRange, &range) else { return nil }
        guard range.location > 0 else { return "" }
        var previous = CFRange(location: range.location - 1, length: 1)
        var result: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &previous),
              AXUIElementCopyParameterizedAttributeValue(
                  element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &result) == .success
        else { return nil }
        return result as? String
    }

    private static func endsWord(_ text: String) -> Bool {
        guard let character = text.last else { return false }
        return character.isLetter || character.isNumber || ".,;:!?)…".contains(character)
    }

    /// For apps that do not describe their text: same app, and no key or click since our last paste.
    private func continuesLastPaste(in app: pid_t) -> Bool {
        guard let lastPaste, lastPaste.app == app else { return false }
        let elapsed = ProcessInfo.processInfo.systemUptime - lastPaste.time
        return [CGEventType.keyDown, .leftMouseDown].allSatisfy {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > elapsed
        }
    }
}
