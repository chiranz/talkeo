import AppKit
import AVFoundation
import ServiceManagement
import TinyFlowCore

@MainActor
final class Settings: ObservableObject {
    @Published var hotkey: Hotkey { didSet { defaults.set(hotkey.rawValue, forKey: "hotkey") } }
    @Published var showsIdleBar: Bool { didSet { defaults.set(showsIdleBar, forKey: "showsIdleBar") } }
    @Published var keepsHistory: Bool { didSet { defaults.set(keepsHistory, forKey: "keepsHistory") } }
    @Published var keepsAudio: Bool { didSet { defaults.set(keepsAudio, forKey: "keepsAudio") } }
    @Published var dictionary: String {
        didSet {
            defaults.set(dictionary, forKey: "dictionary")
            words = WordList(parsing: dictionary)
        }
    }
    private(set) var words: WordList
    /// Why "Open at login" did not change.
    @Published private(set) var loginProblem: String?
    private let defaults: UserDefaults

    static let starterDictionary = """
    TypeScript
    Darjeeling
    next js => Next.js
    postguzz => Postgres
    """

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hotkey = defaults.string(forKey: "hotkey").flatMap(Hotkey.init) ?? .fn
        showsIdleBar = defaults.object(forKey: "showsIdleBar") as? Bool ?? true
        keepsHistory = defaults.bool(forKey: "keepsHistory")
        keepsAudio = defaults.bool(forKey: "keepsAudio")
        let dictionary = defaults.string(forKey: "dictionary") ?? Self.starterDictionary
        self.dictionary = dictionary
        words = WordList(parsing: dictionary)
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            loginProblem = nil
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                loginProblem = error.localizedDescription
                NSLog("TinyFlow: could not change the login item: \(error.localizedDescription)")
            }
            if newValue, SMAppService.mainApp.status == .requiresApproval {
                loginProblem = "Switch TinyFlow on in System Settings > General > Login Items."
                SMAppService.openSystemSettingsLoginItems()
            }
        }
    }
}

@MainActor
final class Permissions: ObservableObject {
    @Published private(set) var microphone = false
    @Published private(set) var accessibility = false
    @Published private(set) var wisprIsRunning = false

    var allGranted: Bool { microphone && accessibility }

    init() { refresh() }

    func refresh() {
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let ax = Self.controlsAllApps()
        let wispr = NSWorkspace.shared.runningApplications.contains { $0.localizedName == "Wispr Flow" }
        if mic != microphone { microphone = mic }
        if ax != accessibility { accessibility = ax }
        if wispr != wisprIsRunning { wisprIsRunning = wispr }
    }

    func askForMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        } else {
            openPrivacySettings("Privacy_Microphone")
        }
    }

    func askForAccessibility() {
        _ = Self.controlsAllApps(prompt: true)
        openPrivacySettings("Privacy_Accessibility")
    }

    /// From macOS 27.3 Accessibility can be granted for chosen apps only. `AXIsProcessTrusted` then says yes,
    /// but the keyboard stays silent, so ask about all apps. Looked up by name because older SDKs lack the constants.
    nonisolated static func controlsAllApps(prompt: Bool = false) -> Bool {
        func constant(_ name: String) -> String? {
            dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { $0.load(as: CFString.self) as String }
        }
        var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt]
        if let target = constant("kAXTrustedCheckOptionTargetBundleIdentifier"),
           let allApps = constant("kAXTrustedCheckTargetAllApplications") {
            options[target] = allApps
        }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func openPrivacySettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
