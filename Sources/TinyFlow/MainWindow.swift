import SwiftUI
import TinyFlowCore

@MainActor
final class MainWindow {
    private let window: NSWindow

    init(settings: Settings, permissions: Permissions) {
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                          backing: .buffered, defer: true)
        window.title = "TinyFlow"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: MainView(settings: settings, permissions: permissions))
    }

    func show() {
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Otherwise the dictionary starts out focused and stray typing would edit it.
        window.makeFirstResponder(nil)
    }
}

struct MainView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var permissions: Permissions
    @State private var trial = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("TinyFlow").font(.system(size: 30, weight: .semibold)).foregroundStyle(Neon.line).fixedSize()
                Text("Hold \(settings.hotkey.title), talk, let go. Your words land where the cursor is.")
                    .foregroundStyle(.secondary)
            }
            if !permissions.allGranted { permissionRows }
            if permissions.wisprIsRunning, settings.hotkey == .fn {
                Label("Wispr Flow is running and also uses Fn. Quit it, or pick another key below.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.yellow)
            }
            shortcuts
            if permissions.allGranted { field("Try it here", text: $trial, height: 64) }
            VStack(alignment: .leading, spacing: 6) {
                field("Dictionary", text: $settings.dictionary, height: 96)
                Text("One per line. A word to listen for, or “what it heard => what you meant”.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 24) {
                Toggle("Show the bar when idle", isOn: $settings.showsIdleBar)
                Toggle("Open at login", isOn: $settings.opensAtLogin)
            }
            .toggleStyle(.checkbox)
        }
        .padding(EdgeInsets(top: 40, leading: 32, bottom: 28, trailing: 32))
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .background(Neon.ink)
        .tint(Neon.colors[1])
    }

    private var permissionRows: some View {
        VStack(spacing: 12) {
            permission("Microphone", "To hear you. Audio never leaves this Mac.", permissions.microphone,
                       action: permissions.askForMicrophone)
            permission("Accessibility", "To notice the key and paste anywhere. On macOS 27.3 and later, click “Override System Protections”: with “Choose Apps” the key does nothing. If it still does nothing afterwards, quit and reopen TinyFlow.", permissions.accessibility,
                       action: permissions.askForAccessibility)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Neon.line.opacity(0.6)))
    }

    private func permission(_ name: String, _ reason: String, _ granted: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(reason).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Label("Allowed", systemImage: "checkmark").foregroundStyle(.secondary)
            } else {
                Button("Allow", action: action)
            }
        }
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Dictation key", selection: $settings.hotkey) {
                ForEach(Hotkey.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .fixedSize()
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 5) {
                shortcut("Double-tap", "Hands-free. Press once more to insert.")
                shortcut("Key + Space", "Switch to hands-free while holding.")
                shortcut("Esc", "Cancel.")
                shortcut("⌃⌘V", "Paste the last dictation again.")
            }
            .font(.callout)
        }
    }

    private func shortcut(_ keys: String, _ meaning: String) -> some View {
        GridRow {
            Text(keys).fontWeight(.medium)
            Text(meaning).foregroundStyle(.secondary)
        }
    }

    private func field(_ title: String, text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fontWeight(.medium)
            TextEditor(text: text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06)))
                .accessibilityLabel(title)
        }
    }
}
