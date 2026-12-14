import SwiftUI

// MARK: - Task detail (do the task: steps, done, skip, focus)

struct TaskDetailSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let taskId: UUID
    let date: Date
    var onCelebrate: () -> Void
    var onFocus: (PlanTask) -> Void

    @State private var editing: EditorContext?
    @State private var newStep = ""
    @State private var confirmDelete = false
    @FocusState private var stepFocused: Bool

    var body: some View {
        Group {
            if let task = store.task(withId: taskId) {
                content(task)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(32)
        .sheet(item: $editing) { ctx in
            TaskEditor(task: ctx.task, isNew: false, date: ctx.date)
                .environmentObject(store)
        }
    }

    private func content(_ task: PlanTask) -> some View {
        let status = store.status(of: task, on: date)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                headerBlock(task)
                actions(task, status: status)
                    .padding(.top, 18)
                stepsBlock(task)
                    .padding(.top, 24)
                if !task.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Notes")
                        Text(task.notes)
                            .font(.system(size: 15.5))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .padding(.top, 22)
                }
                Color.clear.frame(height: 30)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
            if task.isRepeating {
                Button("Remove from this day only") {
                    store.delete(task, onlyOn: date)
                    dismiss()
                }
                Button("Delete from every day", role: .destructive) {
                    store.delete(task, onlyOn: nil)
                    dismiss()
                }
            } else {
                Button("Delete", role: .destructive) {
                    store.delete(task, onlyOn: nil)
                    dismiss()
                }
            }
        }
    }

    private func headerBlock(_ task: PlanTask) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                EmojiBadge(emoji: task.emoji, color: Pastel.of(task.color).color, size: 52)
                Spacer()
                CircleIconButton(systemName: "pencil", size: 38) {
                    editing = EditorContext(task: task, isNew: false, date: date)
                }
                CircleIconButton(systemName: "trash", size: 38) {
                    confirmDelete = true
                }
            }
            Text(task.title)
                .font(AppFont.display(26))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Pill(tod: task.timeOfDay)
                Text(metaLine(task))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Theme.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    private func metaLine(_ task: PlanTask) -> String {
        var parts: [String] = []
        if let start = task.startMinute { parts.append(Day.timeString(start)) }
        parts.append(Day.duration(task.minutes))
        parts.append(task.repeatSummary)
        return parts.joined(separator: " · ")
    }

    private func actions(_ task: PlanTask, status: TaskStatus?) -> some View {
        HStack(spacing: 10) {
            ActionCapsule(title: status == .done ? "Undo" : "Done", icon: "checkmark", fill: .white, foreground: .black) {
                if store.toggleDone(task, on: date) {
                    Haptics.success()
                    onCelebrate()
                    dismiss()
                } else {
                    Haptics.light()
                }
            }
            ActionCapsule(title: status == .skipped ? "Unskip" : "Skip", icon: "forward.fill", fill: Theme.elevated, foreground: .white) {
                Haptics.medium()
                store.toggleSkip(task, on: date)
            }
            ActionCapsule(title: "Focus", icon: "timer", fill: Theme.button, foreground: .white) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onFocus(task) }
            }
        }
    }

    private func stepsBlock(_ task: PlanTask) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                FieldLabel(text: "Tiny steps")
                Spacer()
                if !task.subtasks.isEmpty {
                    let done = task.subtasks.filter { store.isSubtaskDone($0, of: task, on: date) }.count
                    Text("\(done)/\(task.subtasks.count)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.secondaryText)
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: done)
                }
            }
            if task.subtasks.isEmpty {
                Text("Feeling stuck? Break it into steps so small they feel easy.")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.tertiaryText)
            }
            ForEach(task.subtasks) { sub in
                let isDone = store.isSubtaskDone(sub, of: task, on: date)
                Button {
                    Haptics.selection()
                    store.toggleSubtask(sub, of: task, on: date)
                } label: {
                    HStack(spacing: 11) {
                        CheckCircle(status: isDone ? .done : nil, size: 20)
                        Text(sub.title)
                            .font(.system(size: 15))
                            .strikethrough(isDone, color: Theme.secondaryText)
                            .foregroundColor(isDone ? Theme.secondaryText : .white)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(.horizontal, 13)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
            }
            HStack(spacing: 11) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.hint)
                TextField("", text: $newStep, prompt: Text("Add a tiny step").foregroundColor(Theme.tertiaryText))
                    .font(.system(size: 15))
                    .foregroundColor(.white)
                    .focused($stepFocused)
                    .submitLabel(.next)
                    .onSubmit { addStep(to: task) }
            }
            .padding(.horizontal, 13)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
            )
        }
    }

    private func addStep(to task: PlanTask) {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var updated = task
        updated.subtasks.append(Subtask(title: title))
        store.update(updated)
        newStep = ""
        stepFocused = true
    }
}

struct ActionCapsule: View {
    let title: String
    let icon: String
    let fill: Color
    let foreground: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12.5, weight: .bold))
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            .foregroundColor(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(Capsule().fill(fill))
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Task editor (create / edit)

struct TaskEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    let date: Date
    private let originalRepeating: Bool
    private let durations = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    @State private var task: PlanTask
    @State private var hasTime: Bool
    @State private var time: Date
    @State private var repeatMode: RepeatMode
    @State private var customDays: Set<Int>
    @State private var emojiTouched: Bool
    @State private var showEmojis = false
    @State private var newStep = ""
    @FocusState private var titleFocused: Bool

    enum RepeatMode: String, CaseIterable, Identifiable {
        case once, daily, weekdays, weekends, custom
        var id: String { rawValue }

        var title: String {
            switch self {
            case .once: return "Just once"
            case .daily: return "Every day"
            case .weekdays: return "Weekdays"
            case .weekends: return "Weekends"
            case .custom: return "Custom"
            }
        }

        static func from(_ days: [Int]) -> RepeatMode {
            let set = Set(days)
            if set.isEmpty { return .once }
            if set.count == 7 { return .daily }
            if set == Set([2, 3, 4, 5, 6]) { return .weekdays }
            if set == Set([1, 7]) { return .weekends }
            return .custom
        }
    }

    init(task: PlanTask, isNew: Bool, date: Date) {
        self.isNew = isNew
        self.date = date
        self.originalRepeating = task.isRepeating
        _task = State(initialValue: task)
        _hasTime = State(initialValue: task.startMinute != nil)
        _time = State(initialValue: Day.date(date, minute: task.startMinute ?? task.timeOfDay.defaultStartMinute))
        _repeatMode = State(initialValue: RepeatMode.from(task.repeatDays))
        _customDays = State(initialValue: Set(task.repeatDays.isEmpty ? [Day.weekday(date)] : task.repeatDays))
        _emojiTouched = State(initialValue: !isNew)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    titleBlock
                    if showEmojis { emojiGrid }
                    whenBlock
                    durationBlock
                    repeatBlock
                    colorBlock
                    stepsBlock
                    notesBlock
                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .onAppear {
            if isNew {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true }
            }
        }
        .onChange(of: task.title) { value in
            if !emojiTouched {
                task.emoji = EmojiGuesser.emoji(for: value, fallback: "✨")
            }
        }
        .onChange(of: time) { value in
            if hasTime { task.timeOfDay = TimeOfDay.from(minute: Day.minuteOfDay(value)) }
        }
        .onChange(of: hasTime) { on in
            if on { task.timeOfDay = TimeOfDay.from(minute: Day.minuteOfDay(time)) }
        }
    }

    private var canSave: Bool {
        !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var topBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 16))
                .foregroundColor(Theme.secondaryText)
            Spacer()
            Text(isNew ? "New task" : "Edit task")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            Button("Save") { save() }
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(canSave ? Theme.hint : Theme.tertiaryText)
                .disabled(!canSave)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    private var titleBlock: some View {
        HStack(spacing: 14) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showEmojis.toggle() }
            } label: {
                EmojiBadge(emoji: task.emoji, color: Pastel.of(task.color).color, size: 50)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(Color.white, Theme.button)
                            .offset(x: 4, y: 4)
                    }
            }
            .buttonStyle(PressableStyle())
            TextField("", text: $task.title, prompt: Text("What do you need to do?").foregroundColor(Theme.tertiaryText))
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.white)
                .focused($titleFocused)
                .submitLabel(.done)
                .onSubmit { titleFocused = false }
        }
    }

    private var emojiGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 6) {
            ForEach(Catalog.emojiChoices, id: \.self) { emoji in
                Button {
                    Haptics.selection()
                    task.emoji = emoji
                    emojiTouched = true
                    withAnimation(.easeInOut(duration: 0.2)) { showEmojis = false }
                } label: {
                    Text(emoji)
                        .font(.system(size: 22))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(task.emoji == emoji ? Theme.chipSelected : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
    }

    private var whenBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            FieldLabel(text: "When")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TimeOfDay.allCases) { tod in
                        Button {
                            Haptics.selection()
                            pick(tod)
                        } label: {
                            Pill(tod: tod)
                                .opacity(task.timeOfDay == tod ? 1 : 0.45)
                                .overlay(Capsule().stroke(Color.white.opacity(task.timeOfDay == tod ? 0.85 : 0), lineWidth: 1.5))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.vertical, 2)
            }
            Toggle(isOn: $hasTime.animation(.easeInOut(duration: 0.2))) {
                Text("Set a start time")
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundColor(.white)
            }
            .tint(Theme.accent)
            if hasTime {
                DatePicker("Start time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
            }
        }
    }

    private func pick(_ tod: TimeOfDay) {
        task.timeOfDay = tod
        if tod == .anytime {
            withAnimation(.easeInOut(duration: 0.2)) { hasTime = false }
        } else if hasTime {
            time = Day.date(date, minute: tod.defaultStartMinute)
        }
    }

    private var durationBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                FieldLabel(text: "How long")
                Spacer()
                Text(Day.duration(task.minutes))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3, dampingFraction: 0.85), value: task.minutes)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(durations, id: \.self) { m in
                        Button {
                            Haptics.selection()
                            task.minutes = m
                        } label: {
                            SelectCapsule(title: Day.duration(m), selected: task.minutes == m)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.vertical, 2)
            }
            Stepper(value: $task.minutes, in: 1...600, step: 5) {
                Text("Fine-tune")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.secondaryText)
            }
        }
    }

    private var repeatBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            FieldLabel(text: "Repeat")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RepeatMode.allCases) { mode in
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.2)) { repeatMode = mode }
                        } label: {
                            SelectCapsule(title: mode.title, selected: repeatMode == mode)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.vertical, 2)
            }
            if repeatMode == .custom {
                HStack(spacing: 8) {
                    ForEach(1...7, id: \.self) { weekday in
                        Button {
                            Haptics.selection()
                            if customDays.contains(weekday) {
                                if customDays.count > 1 { customDays.remove(weekday) }
                            } else {
                                customDays.insert(weekday)
                            }
                        } label: {
                            Text(Calendar.current.veryShortWeekdaySymbols[weekday - 1])
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(customDays.contains(weekday) ? Theme.chipSelected : Theme.chip))
                                .overlay(Circle().stroke(customDays.contains(weekday) ? Theme.hint : Theme.chipBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var colorBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            FieldLabel(text: "Color")
            ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Pastel.allCases) { pastel in
                    Button {
                        Haptics.selection()
                        task.color = pastel.rawValue
                    } label: {
                        Circle()
                            .fill(pastel.color)
                            .frame(width: 26, height: 26)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: task.color == pastel.rawValue ? 2.5 : 0)
                                    .padding(-4)
                            )
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
            }
        }
    }

    private var stepsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "Tiny steps")
            Text("Big task? Break it into small, doable steps.")
                .font(.system(size: 13))
                .foregroundColor(Theme.tertiaryText)
            ForEach(task.subtasks) { sub in
                HStack(spacing: 11) {
                    Circle()
                        .strokeBorder(Theme.secondaryText, lineWidth: 1.5)
                        .frame(width: 18, height: 18)
                    Text(sub.title)
                        .font(.system(size: 15))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { task.subtasks.removeAll { $0.id == sub.id } }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Theme.tertiaryText)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 13)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
            }
            HStack(spacing: 11) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.hint)
                TextField("", text: $newStep, prompt: Text("Add a step").foregroundColor(Theme.tertiaryText))
                    .font(.system(size: 15))
                    .foregroundColor(.white)
                    .submitLabel(.next)
                    .onSubmit { addStep() }
            }
            .padding(.horizontal, 13)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
            )
        }
    }

    private var notesBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "Notes")
            TextEditor(text: $task.notes)
                .scrollContentBackground(.hidden)
                .font(.system(size: 15.5))
                .foregroundColor(.white)
                .frame(minHeight: 90)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
        }
    }

    private func addStep() {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        task.subtasks.append(Subtask(title: title))
        newStep = ""
    }

    private func save() {
        var t = task
        t.title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.title.isEmpty else { return }
        if hasTime {
            let minute = Day.minuteOfDay(time)
            t.startMinute = minute
            t.timeOfDay = TimeOfDay.from(minute: minute)
        } else {
            t.startMinute = nil
        }
        let days: [Int]
        switch repeatMode {
        case .once: days = []
        case .daily: days = [1, 2, 3, 4, 5, 6, 7]
        case .weekdays: days = [2, 3, 4, 5, 6]
        case .weekends: days = [1, 7]
        case .custom: days = customDays.sorted()
        }
        t.repeatDays = days
        if days.isEmpty {
            if originalRepeating || t.date == nil { t.date = Day.key(date) }
        } else {
            t.date = nil
            if isNew || !originalRepeating { t.startDate = Day.key(date) }
        }
        if isNew { store.add(t) } else { store.update(t) }
        Haptics.success()
        dismiss()
    }
}
