import SwiftUI

/// The small floating bar. It never takes focus, so the text field you are in stays active.
@MainActor
final class FlowBar {
    private let panel: NSPanel
    private static let size = NSSize(width: 380, height: 84)

    init(dictation: Dictation, settings: Settings) {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.canHide = false // Hiding the window with Cmd+H leaves the bar.
        panel.contentView = ClickThroughHost(rootView: FlowBarView(dictation: dictation, settings: settings))
    }

    func show() { panel.orderFrontRegardless() }

    func followMouse() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) else { return }
        let area = screen.visibleFrame
        let origin = NSPoint(x: area.midX - Self.size.width / 2, y: area.minY)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }
}

/// Reacts to the first click even though the app is in the background.
private final class ClickThroughHost: NSHostingView<FlowBarView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct FlowBarView: View {
    @ObservedObject var dictation: Dictation
    @ObservedObject var settings: Settings

    var body: some View {
        BarContent(phase: dictation.phase, levels: dictation.levels, showsIdleBar: settings.showsIdleBar,
                   start: dictation.startFromBar, finish: dictation.finishFromBar, cancel: dictation.cancelFromBar)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .animation(.spring(duration: 0.28, bounce: 0.15), value: dictation.phase)
    }
}

struct BarContent: View {
    let phase: Dictation.Phase
    let levels: [Float]
    let showsIdleBar: Bool
    var start: () -> Void = {}
    var finish: () -> Void = {}
    var cancel: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if phase == .idle {
            if showsIdleBar { idle }
        } else {
            active
        }
    }

    private var idle: some View {
        Button(action: start) {
            Capsule().fill(Neon.ink.opacity(0.75))
                .overlay(Capsule().strokeBorder(Neon.line.opacity(0.7), lineWidth: 1))
                .frame(width: 44, height: 9)
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start dictation")
        .help("Click to dictate")
    }

    private var active: some View {
        HStack(spacing: 10) {
            if phase == .handsFree { control("xmark", "Cancel dictation", action: cancel) }
            content
            if phase == .handsFree { control("stop.fill", "Finish and insert", isPrimary: true, action: finish) }
        }
        .padding(.horizontal, phase == .handsFree ? 6 : 16)
        .frame(height: 36)
        .background { glowingCapsule }
        .padding(.bottom, 20)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .message(let text):
            Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white).lineLimit(1).fixedSize()
        case .transcribing:
            TimelineView(.animation(paused: reduceMotion)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                wave { index in 0.18 + 0.16 * (1 + sin(time * 9 - Double(index) * 0.55)) }
            }
        default:
            wave { index in Double(levels[index]) }
                .animation(.easeOut(duration: 0.09), value: levels)
        }
    }

    private func wave(_ height: @escaping (Int) -> Double) -> some View {
        Neon.line
            .frame(width: CGFloat(Dictation.barCount) * 6 - 3, height: 22)
            .mask {
                HStack(spacing: 3) {
                    ForEach(0..<Dictation.barCount, id: \.self) { index in
                        Capsule().frame(width: 3, height: 3 + 19 * height(index))
                    }
                }
            }
            .accessibilityLabel(phase == .transcribing ? "Transcribing" : "Listening")
    }

    private var glowingCapsule: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let ring = Neon.ring(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) * 60)
            ZStack {
                Capsule().fill(ring).blur(radius: 11).opacity(0.4 + 0.4 * Double(levels.last ?? 0))
                Capsule().fill(Neon.ink)
                Capsule().strokeBorder(ring, lineWidth: 1.5)
            }
        }
    }

    private func control(_ symbol: String, _ label: String, isPrimary: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(isPrimary ? AnyShapeStyle(Neon.line) : AnyShapeStyle(.white.opacity(0.14))))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}
