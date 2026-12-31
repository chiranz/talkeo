import SwiftUI
import TinyFlowCore

struct HistoryView: View {
    @ObservedObject var history: History
    @ObservedObject var settings: Settings
    @ObservedObject var navigation: Navigation
    @State private var selected: UUID?
    @State private var expanded: Set<UUID> = []
    @State private var fixing: UUID?
    /// Kept here, because a row forgets everything when it is scrolled away.
    @State private var draft = ""
    @State private var corrections: [Correction] = []
    @State private var remembered: [String] = []
    @State private var dictionaryBefore = ""
    @State private var learned: (note: String, previousDictionary: String?)?
    @FocusState private var hasFocus: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let problem = history.problem {
                Label("History: \(problem)", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.yellow).padding(.horizontal, 32).padding(.bottom, 8)
            }
            if history.entries.isEmpty {
                empty
            } else {
                if !settings.keepsHistory { offNotice }
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            if !history.deleted.isEmpty { undo } else if let correction = corrections.first { question(correction) } else if let learned { note(learned) }
        }
        .animation(.easeOut(duration: 0.2), value: corrections)
        .onChange(of: history.entries.map(\.id)) { _, ids in
            if let fixing, !ids.contains(fixing) { self.fixing = nil; hasFocus = true }
        }
        .task(id: learned?.note) {
            guard learned != nil, (try? await Task.sleep(for: .seconds(6))) != nil else { return }
            learned = nil
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: history.entries.map(\.id))
        .animation(.easeOut(duration: 0.2), value: history.deleted.count)
    }

    // MARK: List

    /// Entries are newest first, so each day is one run of them. Days are those of the current time zone, which after
    /// a journey need not be the folders'.
    private var days: [(day: Date, entries: [HistoryEntry])] {
        history.entries.reduce(into: []) { days, entry in
            let day = Calendar.current.startOfDay(for: entry.time)
            if days.last?.day == day { days[days.count - 1].entries.append(entry) } else { days.append((day, [entry])) }
        }
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(days, id: \.day) { day, entries in
                        Text(Self.title(of: day))
                            .font(.system(size: 11, weight: .semibold)).textCase(.uppercase)
                            .foregroundStyle(.white.opacity(0.45))
                            .padding(EdgeInsets(top: 18, leading: 12, bottom: 4, trailing: 0))
                            .accessibilityAddTraits(.isHeader)
                        ForEach(entries) { entry in
                            HistoryRow(entry: entry, history: history, isSelected: hasFocus && selected == entry.id,
                                       isExpanded: expanded.contains(entry.id), isFixing: fixing == entry.id,
                                       draft: $draft, timesShown: navigation.timesShown,
                                       toggleExpanded: { expanded.formSymmetricDifference([entry.id]) },
                                       startFixing: { draft = entry.text; fixing = entry.id },
                                       endFixing: { finishFixing(entry, saving: $0) })
                                .id(entry.id)
                                .transition(.opacity)
                        }
                    }
                }
                // Rows reach into the margin, so that their text lines up with the title.
                .padding(EdgeInsets(top: 0, leading: 20, bottom: 24, trailing: 20))
            }
            .focusable()
            .focusEffectDisabled()
            .focused($hasFocus)
            .onKeyPress(.downArrow) { move(1, scroll) }
            .onKeyPress(.upArrow) { move(-1, scroll) }
            .onKeyPress(.return) { act(history.copy) }
            .onKeyPress(.space) { act { if $0.audio != nil { history.togglePlaying($0) } } }
            // What the Mac's Delete key sends, which is not `.delete`. Without repeats, so holding it deletes one.
            .onKeyPress(keys: ["\u{7F}"], phases: .down) { _ in act(deleteAndSelectNext) }
            .background {
                Button("Copy") { _ = act(history.copy) }
                    .keyboardShortcut("c").disabled(selected == nil || fixing != nil).opacity(0).accessibilityHidden(true)
            }
            .onAppear { hasFocus = true }
            .onChange(of: navigation.timesShown) { if fixing == nil { hasFocus = true } }
        }
    }

    private func move(_ step: Int, _ scroll: ScrollViewProxy) -> KeyPress.Result {
        let entries = history.entries
        guard fixing == nil, !entries.isEmpty else { return .ignored }
        let current = entries.firstIndex { $0.id == selected }
        let next = current.map { min(max($0 + step, 0), entries.count - 1) } ?? 0
        selected = entries[next].id
        scroll.scrollTo(entries[next].id)
        return .handled
    }

    private func act(_ action: @escaping (HistoryEntry) -> Void) -> KeyPress.Result {
        // While a word is being fixed, the keys belong to the text.
        guard fixing == nil, let entry = history.entries.first(where: { $0.id == selected }) else { return .ignored }
        // Not during the view update that key presses arrive in.
        DispatchQueue.main.async { action(entry) }
        return .handled
    }

    private func deleteAndSelectNext(_ entry: HistoryEntry) {
        let entries = history.entries
        if let index = entries.firstIndex(of: entry) {
            selected = (index + 1 < entries.count ? entries[index + 1] : entries.dropLast().last)?.id
        }
        history.delete(entry)
    }

    // MARK: Learning

    private func finishFixing(_ entry: HistoryEntry, saving: Bool) {
        fixing = nil
        hasFocus = true
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard saving, !text.isEmpty, text != entry.text else { return }
        history.change(entry, to: text)
        let found = Correction.all(from: entry.text, to: text)
        corrections = found.filter { lesson(of: $0) != .nothing }
        remembered = []
        dictionaryBefore = settings.dictionary
        learned = corrections.isEmpty && !found.isEmpty ? ("Fixed here only, because these are ordinary words.", nil) : nil
    }

    private func answer(_ correction: Correction, remember: Bool) {
        if remember {
            settings.dictionary = correction.adding(lesson(of: correction), to: settings.dictionary)
            remembered.append("“\(correction.wanted)”")
        }
        corrections.removeFirst()
        // One Undo for all of them, once the questions are over.
        if corrections.isEmpty, !remembered.isEmpty {
            learned = ("Added \(remembered.formatted()) to your dictionary.", dictionaryBefore)
        }
    }

    private func lesson(of correction: Correction) -> Correction.Lesson {
        correction.lesson {
            NSSpellChecker.shared.checkSpelling(of: $0, startingAt: 0, language: "en", wrap: false,
                                                inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
    }

    private func question(_ correction: Correction) -> some View {
        let listens = lesson(of: correction) == .listen
        return VStack(alignment: .leading, spacing: 10) {
            Text(listens ? "Listen for “\(correction.wanted)” from now on?"
                         : "Always write “\(correction.wanted)” for “\(correction.heard)”?").fontWeight(.medium)
            if listens {
                Text("“\(correction.heard)” stays as it is, because it can be right too.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            HStack {
                Button("Remember") { answer(correction, remember: true) }.buttonStyle(.borderedProminent)
                Button("Just This Once") { answer(correction, remember: false) }
            }
        }
        .padding(16)
        .frame(maxWidth: 360, alignment: .leading)
        .modifier(Floating(shape: RoundedRectangle(cornerRadius: 14)))
    }

    private func note(_ learned: (note: String, previousDictionary: String?)) -> some View {
        HStack(spacing: 12) {
            Text(learned.note).foregroundStyle(.white.opacity(0.8))
            if let previous = learned.previousDictionary {
                Button("Undo") { settings.dictionary = previous; self.learned = nil }
                    .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Neon.line)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        .modifier(Floating(shape: Capsule()))
    }

    static func title(of time: Date) -> String {
        if Calendar.current.isDateInToday(time) { return "Today" }
        if Calendar.current.isDateInYesterday(time) { return "Yesterday" }
        return time.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    // MARK: Around the list

    private var offNotice: some View {
        HStack {
            Text("History is off, so new dictations are not kept.").foregroundStyle(.secondary)
            Spacer()
            Button("Turn on") { settings.keepsHistory = true }
        }
        .font(.callout).padding(.horizontal, 32).padding(.top, 8)
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform").font(.system(size: 40, weight: .light)).foregroundStyle(Neon.line).opacity(0.8)
                .accessibilityHidden(true)
            if settings.keepsHistory {
                Text("Your dictations will appear here").font(.system(size: 15, weight: .medium))
                Text("Hold \(settings.hotkey.title) and talk.").foregroundStyle(.secondary)
            } else {
                Text("Find what you said earlier").font(.system(size: 15, weight: .medium))
                Text("TinyFlow can keep your dictations for \(HistoryStore.days) days.\nThey stay on this Mac.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Keep history") { settings.keepsHistory = true }
                    .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 6)
            }
            Toggle("Also keep audio, to listen again", isOn: $settings.keepsAudio).toggleStyle(.checkbox)
        }
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var undo: some View {
        HStack(spacing: 12) {
            Text(history.deleted.count == 1 ? "Deleted" : "\(history.deleted.count) deleted").foregroundStyle(.white.opacity(0.8))
            Button("Undo", action: history.undoDelete).buttonStyle(.plain).fontWeight(.semibold)
                .foregroundStyle(Neon.line).keyboardShortcut("z").disabled(fixing != nil)
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        .modifier(Floating(shape: Capsule()))
    }
}

/// A message over the bottom of the list.
private struct Floating<Outline: InsettableShape>: ViewModifier {
    let shape: Outline

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13))
            .background(shape.fill(Color(white: 0.16)))
            .overlay(shape.strokeBorder(.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
            .padding(.bottom, 20)
            .transition(.opacity)
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    @ObservedObject var history: History
    let isSelected: Bool
    let isExpanded: Bool
    let isFixing: Bool
    @Binding var draft: String
    let timesShown: Int
    let toggleExpanded: () -> Void
    let startFixing: () -> Void
    /// Whether to save the draft.
    let endFixing: (Bool) -> Void
    @FocusState private var isWriting: Bool
    @State private var isHovered = false

    private var isPlaying: Bool { history.playing == entry.id }
    private var isCopied: Bool { history.copied == entry.id }
    private var showsButtons: Bool { isHovered || isSelected || isPlaying }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Text(entry.time.formatted(date: .omitted, time: .shortened))
                    .monospacedDigit().foregroundStyle(.white.opacity(0.4)).opacity(isCopied ? 0 : 1)
                Text("Copied").fontWeight(.semibold).foregroundStyle(Neon.line).opacity(isCopied ? 1 : 0)
            }
            .font(.system(size: 11)).lineLimit(1).padding(.top, 2)
            .frame(width: 62, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                if isFixing { editor } else {
                    Text(entry.text).font(.system(size: 13)).lineSpacing(3)
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(isExpanded ? nil : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if isPlaying { Waveform(bars: entry.bars ?? [], progress: history.progress) }
            }

            // Always takes its space, so that the text never moves.
            HStack(spacing: 0) {
                if entry.audio != nil {
                    icon(isPlaying && !history.isPaused ? "pause.fill" : "play.fill", "Play", isBright: isPlaying) {
                        history.togglePlaying(entry)
                    }
                    .opacity(showsButtons ? 1 : 0)
                }
                icon("doc.on.doc", "Copy") { history.copy(entry) }.opacity(showsButtons ? 1 : 0)
                Menu { actions } label: {
                    Image(systemName: "ellipsis").font(.system(size: 13)).frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .foregroundStyle(.white.opacity(showsButtons ? 0.8 : 0.3))
            }
            .opacity(isFixing ? 0 : 1).disabled(isFixing)
            .padding(.top, -3)
            .frame(width: 80, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(isPlaying || isFixing ? 0.07 : showsButtons ? 0.05 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { if !isFixing { history.copy(entry) } }
        .onHover { isHovered = $0 }
        .contextMenu { actions }
        .help("Click to copy")
        .animation(.easeOut(duration: 0.12), value: showsButtons)
        .animation(.easeOut(duration: 0.15), value: isCopied)
        .accessibilityElement(children: isFixing ? .contain : .ignore)
        .accessibilityLabel("\(entry.time.formatted(date: .omitted, time: .shortened)), \(entry.text)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { history.copy(entry) }
        .accessibilityActions { actions }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Dictated text", text: $draft, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 13))
                .focused($isWriting)
                .onSubmit { endFixing(true) }
                .onExitCommand { endFixing(false) }
            HStack {
                Button("Save") { endFixing(true) }.buttonStyle(.borderedProminent)
                Button("Cancel") { endFixing(false) }
            }
            .controlSize(.small)
        }
        .onAppear { isWriting = true }
        .onChange(of: timesShown) {
            // Showing the window takes the focus away.
            isWriting = false
            DispatchQueue.main.async { isWriting = true }
        }
        .onChange(of: isWriting) {
            guard isWriting else { return }
            // A text field starts with everything selected, and the first key would replace it all.
            DispatchQueue.main.async { NSApp.sendAction(#selector(NSResponder.moveToEndOfDocument), to: nil, from: nil) }
        }
    }

    @ViewBuilder private var actions: some View {
        Button("Copy") { history.copy(entry) }
        Button("Fix a Word…", action: startFixing)
        if entry.audio != nil {
            Button(isPlaying && !history.isPaused ? "Pause" : "Play") { history.togglePlaying(entry) }
        }
        Button(isExpanded ? "Show Less" : "Show Full Text", action: toggleExpanded)
        if entry.audio != nil { Button("Show Audio in Finder") { history.showAudioInFinder(entry) } }
        Divider()
        Button("Delete", role: .destructive) { history.delete(entry) }
    }

    private func icon(_ name: String, _ title: String, isBright: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 12)).frame(width: 24, height: 24).contentShape(Rectangle())
                .foregroundStyle(isBright ? AnyShapeStyle(Neon.line) : AnyShapeStyle(.white.opacity(0.7)))
        }
        .buttonStyle(.plain).help(title)
    }
}

/// The recording's loudness, filling with colour as it plays.
private struct Waveform: View {
    let bars: [Float]
    let progress: Double

    var body: some View {
        GeometryReader { area in
            shape.foregroundStyle(.white.opacity(0.18))
            shape.foregroundStyle(Neon.line)
                .mask(alignment: .leading) { Rectangle().frame(width: area.size.width * progress) }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }

    private var shape: some View {
        HStack(spacing: 3) {
            ForEach(bars.indices, id: \.self) { index in
                Capsule().frame(maxWidth: .infinity).frame(height: max(18 * CGFloat(bars[index]), 2))
            }
        }
        .frame(height: 18)
    }
}
