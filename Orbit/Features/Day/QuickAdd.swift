import SwiftUI

/// Opens the quick add bar for one part of a day, or for one list.
struct QuickAddContext: Identifiable {
    let id = UUID()
    var draft: EntryDraft
}

/// One line to type or say, the two choices that matter, and a way to the full page. Sits on the keyboard.
struct QuickAddBar: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = SpeechTranscriber()

    /// Opens the full page with what's been typed so far.
    var onMore: (EntryDraft) -> Void

    @State private var draft: EntryDraft
    /// True from Speak until the words are used. The last words can arrive a moment after Stop.
    @State private var hearing = false
    @FocusState private var focused: Bool

    private let blank: EntryDraft
    private let durations = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    init(context: QuickAddContext, onMore: @escaping (EntryDraft) -> Void) {
        self.onMore = onMore
        blank = context.draft
        _draft = State(initialValue: context.draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("", text: $draft.title, prompt: Text(prompt).foregroundColor(Theme.tertiaryText))
                .font(AppFont.display(23))
                .foregroundColor(.white)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(add)
                .frame(height: 36)
            Spacer(minLength: 14)
            HStack(spacing: 7) {
                if draft.place == .day {
                    timeChip
                    durationChip
                } else {
                    listChip
                    priorityChip
                }
                Button {
                    Haptics.light()
                    hearing = false
                    speech.stop()
                    onMore(draft)
                } label: {
                    chip("•••")
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("More options")
                Spacer(minLength: 2)
                endButton
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(136)])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color(hex: 0x1A1A1D))
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 32)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focused = true }
        }
        .onDisappear { speech.stop() }
        .onChange(of: draft.title) { value in
            if !draft.emojiTouched { draft.emoji = EmojiGuesser.emoji(for: value, fallback: draft.place == .day ? "✨" : "📝") }
        }
        .onChange(of: speech.transcript) { value in
            if hearing && !value.isEmpty { draft.title = value }
        }
        .alert("Microphone", isPresented: Binding(get: { speech.errorMessage != nil }, set: { if !$0 { speech.errorMessage = nil } })) {
            Button("OK", role: .cancel) { speech.errorMessage = nil }
        } message: {
            Text(speech.errorMessage ?? "")
        }
    }

    private var prompt: String {
        if speech.isRecording { return "Listening…" }
        if draft.place != .day { return "Add to the list" }
        if Day.isToday(draft.day) { return "What's next?" }
        let away = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: draft.day)).day ?? 0
        return "Something for \(away > 0 && away < 7 ? Day.weekdayName(draft.day) : Day.shortTitle(draft.day))"
    }

    // MARK: Chips

    private func chip(_ text: String, icon: String? = nil) -> some View {
        HStack(spacing: 5) {
            if let icon = icon { Image(systemName: icon).font(.system(size: 9, weight: .semibold)) }
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.3)
                .lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Capsule().fill(Color(hex: 0x303035)))
        .contentShape(Capsule())
    }

    private var timeChip: some View {
        Menu {
            ForEach(TimeOfDay.allCases) { tod in
                Button {
                    Haptics.selection()
                    draft.timeOfDay = tod
                    draft.startMinute = nil
                } label: { Label(tod.label, systemImage: draft.timeOfDay == tod ? "checkmark" : tod.icon) }
            }
        } label: { chip(draft.timeOfDay.label.uppercased()) }
        .accessibilityLabel("Time, \(draft.timeOfDay.label)")
    }

    private var durationChip: some View {
        Menu {
            ForEach(durations, id: \.self) { m in
                Button {
                    Haptics.selection()
                    draft.minutes = m
                } label: {
                    if draft.taskMinutes == m { Label(Day.longDuration(m), systemImage: "checkmark") } else { Text(Day.longDuration(m)) }
                }
            }
        } label: { chip(Day.duration(draft.taskMinutes).uppercased()) }
        .accessibilityLabel("Duration, \(Day.longDuration(draft.taskMinutes))")
    }

    private var currentList: TodoList? {
        if case .list(let id) = draft.place { return store.list(withId: id) }
        return nil
    }

    private var listChip: some View {
        Menu {
            ForEach(store.lists) { list in
                Button {
                    Haptics.selection()
                    draft.place = .list(list.id)
                } label: {
                    if currentList?.id == list.id { Label(list.name, systemImage: "checkmark") } else { Text("\(list.emoji) \(list.name)") }
                }
            }
        } label: { chip((currentList?.name ?? "List").uppercased()) }
        .accessibilityLabel("List, \(currentList?.name ?? "")")
    }

    private var priorityChip: some View {
        Menu {
            ForEach(Priority.allCases) { p in
                Button {
                    Haptics.selection()
                    draft.priority = p
                } label: { Label(p.name, systemImage: draft.priority == p ? "checkmark" : (p.symbol ?? "minus")) }
            }
        } label: { chip(draft.priority == .none ? "PRIORITY" : draft.priority.title, icon: draft.priority.symbol) }
        .accessibilityLabel("Priority, \(draft.priority.name)")
    }

    // MARK: Speak or add

    @ViewBuilder private var endButton: some View {
        if speech.isRecording {
            Button {
                Haptics.medium()
                speech.stop()
                focused = true
            } label: { LightCapsule(title: "Stop", icon: "stop.fill") }
            .buttonStyle(PressableStyle())
        } else if draft.cleanTitle.isEmpty {
            Button {
                Haptics.medium()
                hearing = true
                focused = false
                speech.toggle()
            } label: { LightCapsule(title: "Speak", icon: "waveform") }
            .buttonStyle(PressableStyle())
        } else {
            Button(action: add) { LightCapsule(title: "Add", icon: "arrow.up") }
                .buttonStyle(PressableStyle())
        }
    }

    private func add() {
        guard !draft.cleanTitle.isEmpty else {
            dismiss()
            return
        }
        hearing = false
        speech.stop()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.save(draft) }
        Haptics.success()
        guard draft.place != .day else {
            dismiss()
            return
        }
        // Lists are usually written in one go, so stay open for the next one.
        var next = blank
        next.place = draft.place
        next.priority = draft.priority
        draft = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
    }
}
