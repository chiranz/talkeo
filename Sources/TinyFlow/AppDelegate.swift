import AppKit
import Combine
import TinyFlowCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings()
    private let permissions = Permissions()
    private lazy var dictation = Dictation(settings: settings, permissions: permissions)
    private lazy var keys = KeyListener(hotkey: settings.hotkey)
    private lazy var bar = FlowBar(dictation: dictation, settings: settings)
    private lazy var history = History()
    private lazy var window = MainWindow(settings: settings, permissions: permissions, history: history)
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var subscriptions: Set<AnyCancellable> = []
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.mainMenu()
        // The dictionary is for exact spellings, so macOS must not correct what is typed into it.
        for change in ["QuoteSubstitution", "DashSubstitution", "SpellingCorrection"] {
            UserDefaults.standard.set(false, forKey: "NSAutomatic\(change)Enabled")
        }
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu

        keys.onAction = { [weak self] in self?.dictation.handle($0) }
        keys.onPasteLast = { [weak self] in self?.dictation.pasteLast() }
        dictation.onHandsFreeFromBar = { [weak self] in self?.keys.setHandsFree($0) }
        dictation.onNeedsPermission = { [weak self] in self?.window.show(.settings) }
        dictation.onInserted = { [weak self] text, samples, levels in
            guard let self else { return }
            self.history.keep(text, samples: samples, levels: levels, settings: self.settings)
        }
        settings.$hotkey.dropFirst().sink { [weak self] in self?.keys.use($0) }.store(in: &subscriptions)
        dictation.$phase.sink { [weak self] in
            self?.showStatus($0)
            self?.history.isListening = $0.isListening
        }.store(in: &subscriptions)

        // Locking the screen can hide the key release, so never leave the microphone on behind it.
        let locked = DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsLocked"))
        let slept = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
        locked.merge(with: slept).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.dictation.cancelFromBar() }.store(in: &subscriptions)

        bar.show()
        tick()
        // Permission changes are not announced by macOS, and the bar follows the mouse between screens.
        timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Opened by the user, it shows itself. Started at login, it stays out of the way.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let isLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !permissions.allGranted { window.show(.settings) } else if !isLogin { window.show(.history) }
    }

    /// Closing the window is not quitting: the key keeps working, and the menu bar icon has Quit.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { history.finish() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show(permissions.allGranted ? .history : .settings)
        return false
    }

    private func tick() {
        permissions.refresh()
        keys.update(isAllowed: permissions.accessibility)
        bar.followMouse()
        history.cleanUpDaily()
    }

    private func showStatus(_ phase: Dictation.Phase) {
        let name = phase.isListening ? "waveform.circle.fill" : "waveform"
        status.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "TinyFlow")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let hint = permissions.allGranted ? "Hold \(settings.hotkey.title) and talk" : "Permissions needed"
        menu.addItem(withTitle: hint, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        if dictation.lastText != nil {
            let item = menu.addItem(withTitle: "Copy Last Dictation", action: #selector(copyLast), keyEquivalent: "")
            item.target = self
        }
        menu.addItem(withTitle: "History…", action: #selector(openHistory), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit TinyFlow", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func copyLast() { dictation.copyLast() }
    @objc private func openHistory() { window.show(.history) }
    @objc private func openSettings() { window.show(.settings) }

    /// Without an Edit menu, Cmd+V does nothing in the app's own text fields.
    private static func mainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Hide TinyFlow", action: #selector(NSApplication.hide), keyEquivalent: "h")
        app.addItem(withTitle: "Quit TinyFlow", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        edit.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")
        let main = NSMenu()
        for menu in [app, edit] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
