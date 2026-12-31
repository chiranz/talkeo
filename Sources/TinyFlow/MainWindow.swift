import SwiftUI
import TinyFlowCore

/// Which part of the window is showing.
@MainActor
final class Navigation: ObservableObject {
    enum Tab: String, CaseIterable { case history = "History", settings = "Settings" }

    @Published var tab = Tab.settings
    @Published var timesShown = 0
}

@MainActor
final class MainWindow {
    let window: NSWindow
    private let navigation = Navigation()
    private var closing: NSObjectProtocol?

    init(settings: Settings, permissions: Permissions, history: History) {
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: true)
        window.title = "TinyFlow"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        // The green button makes it as tall as the screen. A full screen would be mostly empty.
        window.collectionBehavior = .fullScreenNone
        window.contentView = NSHostingView(rootView: MainView(
            settings: settings, permissions: permissions, history: history, navigation: navigation, fix: WordFix()))
        window.setContentSize(NSSize(width: 500, height: 680))
        // Dictation carries on without the window, but a recording would play on with no way to stop it.
        closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak history] _ in
            MainActor.assumeIsolated {
                history?.stop()
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    func show(_ tab: Navigation.Tab) {
        navigation.tab = tab
        // In the Dock and Cmd+Tab while there is a window to switch to, and only in the menu bar otherwise.
        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized { window.deminiaturize(nil) } else if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Otherwise the dictionary starts out focused and stray typing would edit it.
        window.makeFirstResponder(nil)
        navigation.timesShown += 1
    }
}

struct MainView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var permissions: Permissions
    @ObservedObject var history: History
    @ObservedObject var navigation: Navigation
    let fix: WordFix
    @State private var trial = ""
    @State private var asksToDeleteAll = false
    @Namespace private var tabLine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("TinyFlow").font(.system(size: 30, weight: .semibold)).foregroundStyle(Neon.line).fixedSize()
                Text("Hold \(settings.hotkey.title), talk, let go. Your words land where the cursor is.")
                    .foregroundStyle(.secondary)
                tabs.padding(.top, 14)
            }
            .padding(EdgeInsets(top: 40, leading: 32, bottom: 0, trailing: 32))
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            switch navigation.tab {
            case .history: HistoryView(history: history, settings: settings, navigation: navigation, fix: fix)
            case .settings: ScrollView { settingsPage }
            }
        }
        .frame(width: 500)
        // Up to the window, or a long history would make it taller than the screen.
        .frame(minHeight: 480, idealHeight: 680, maxHeight: .infinity)
        .background(Neon.ink)
        .tint(Neon.colors[1])
    }

    private var tabs: some View {
        HStack(spacing: 22) {
            ForEach(Navigation.Tab.allCases, id: \.self) { tab in
                let isSelected = navigation.tab == tab
                Button { navigation.tab = tab } label: {
                    Text(tab.rawValue).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(isSelected ? 1 : 0.55))
                        .padding(.bottom, 9)
                        .overlay(alignment: .bottom) {
                            if isSelected { Capsule().fill(Neon.line).frame(height: 2).matchedGeometryEffect(id: "line", in: tabLine) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.2), value: navigation.tab)
    }

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !permissions.allGranted { permissionRows }
            section("Dictation") {
                if permissions.wisprIsRunning, settings.hotkey == .fn {
                    Label("Wispr Flow is running and also uses Fn. Quit it, or pick another key.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.yellow).padding(.vertical, 6)
                }
                row("Dictation key") {
                    Picker("Dictation key", selection: $settings.hotkey) {
                        ForEach(Hotkey.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                shortcut("Go hands-free, then press once to insert", "Double-tap")
                shortcut("Go hands-free while holding the key", "Space")
                shortcut("Cancel", "Esc")
                shortcut("Paste the last dictation again", "⌃⌘V")
                if permissions.allGranted {
                    field("Try it here", text: $trial, height: 56, prompt: "Try it: click here, hold the key and talk.")
                        .padding(.top, 8)
                }
            }
            section("Dictionary") {
                note("One per line: a word to listen for, or “what it heard => what you meant”.")
                    .padding(EdgeInsets(top: 4, leading: 0, bottom: 10, trailing: 0))
                field("Dictionary", text: $settings.dictionary, height: 104)
            }
            section("History") { historySettings }
            section("General") {
                toggle("Show the bar when idle", isOn: $settings.showsIdleBar)
                toggle("Open at login", isOn: $settings.opensAtLogin)
                if let problem = settings.loginProblem { note(problem) }
            }
        }
        .padding(EdgeInsets(top: 0, leading: 32, bottom: 24, trailing: 32))
    }

    @ViewBuilder private var historySettings: some View {
        toggle("Keep history for \(HistoryStore.days) days", "Stays on this Mac, unencrypted, and out of Time Machine.",
               isOn: $settings.keepsHistory)
        toggle("Also keep audio, to listen again", isOn: $settings.keepsAudio)
            .disabled(!settings.keepsHistory).opacity(settings.keepsHistory ? 1 : 0.5)
        row("Delete all history") {
            Button("Delete…") { asksToDeleteAll = true }
                .accessibilityLabel("Delete All History…").disabled(history.entries.isEmpty && history.deleted.isEmpty)
        }
        .confirmationDialog("Delete all history?", isPresented: $asksToDeleteAll) {
            Button("Delete All", role: .destructive, action: history.deleteAll)
        } message: {
            Text("This deletes all kept dictations and recordings. It cannot be undone.")
        }
    }

    private var permissionRows: some View {
        section("Permissions") {
            permission("Microphone", "To hear you. Audio never leaves this Mac.", permissions.microphone,
                       action: permissions.askForMicrophone)
            permission("Accessibility", "To notice the key and paste anywhere.", permissions.accessibility,
                       action: permissions.askForAccessibility)
            if !permissions.accessibility {
                note("On macOS 27.3 and later, click “Override System Protections”: with “Choose Apps” the key does nothing. If it still does nothing afterwards, quit and reopen TinyFlow.")
                    .padding(.top, 2)
            }
        }
    }

    private func permission(_ name: String, _ reason: String, _ granted: Bool, action: @escaping () -> Void) -> some View {
        row(name, reason) {
            if granted {
                Label("Allowed", systemImage: "checkmark").foregroundStyle(.secondary)
            } else {
                Button("Allow", action: action).buttonStyle(.borderedProminent).accessibilityLabel("Allow \(name)")
            }
        }
    }

    // MARK: Building blocks

    /// Looks like a day in the history list.
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .semibold)).textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.45))
                .padding(EdgeInsets(top: 18, leading: 0, bottom: 6, trailing: 0))
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.bottom, 10)
    }

    private func row(_ title: String, _ detail: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(.white.opacity(0.88))
                if let detail { note(detail) }
            }
            Spacer()
            control()
        }
        .padding(.vertical, detail == nil ? 0 : 6)
        .frame(minHeight: 32)
    }

    private func toggle(_ title: String, _ detail: String? = nil, isOn: Binding<Bool>) -> some View {
        row(title, detail) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                .accessibilityHint(detail ?? "")
        }
    }

    private func shortcut(_ meaning: String, _ keys: String) -> some View {
        HStack {
            Text(meaning)
            Spacer()
            Text(keys)
        }
        .font(.system(size: 12)).foregroundStyle(.secondary).frame(height: 24)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ title: String, text: Binding<String>, height: CGFloat, prompt: String = "") -> some View {
        TextEditor(text: text)
            .font(.system(size: 13)).foregroundStyle(.white.opacity(0.88))
            .scrollContentBackground(.hidden)
            .accessibilityLabel(title)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(prompt).foregroundStyle(.secondary).padding(.leading, 5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            // With the editor's own 5 points this makes 12, the same as a history row.
            .padding(.horizontal, 7).padding(.vertical, 10)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))
            .padding(.horizontal, -12)
    }
}
