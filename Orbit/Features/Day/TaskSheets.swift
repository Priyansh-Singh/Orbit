import SwiftUI

// MARK: - Task card (what it is, when it is, and what you can do with it)

struct TaskDetailSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let taskId: UUID
    let date: Date
    var onCelebrate: () -> Void
    var onStart: (PlanTask) -> Void
    /// Runs the timed steps that aren't ticked yet.
    var onRunSteps: (PlanTask, [Subtask]) -> Void

    @ObservedObject private var gemini = Gemini.shared
    /// The task as last seen, so the card doesn't go blank while it slides away after a move or delete.
    @State private var last: PlanTask?
    @State private var editing: EditorContext?
    @State private var rescheduling = false
    @State private var newStep = ""
    @FocusState private var stepFocused: Bool

    var body: some View {
        Group {
            if let task = store.task(withId: taskId) ?? last {
                content(task)
                    .presentationDetents([.height(height(for: task)), .large])
                    .presentationBackground { TintedSheet(color: Color.task(task.color)) }
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .onAppear {
            last = store.task(withId: taskId)
            if Demo.name == "reschedule" { rescheduling = true }
        }
        .onChange(of: store.task(withId: taskId)) { task in
            if let task = task { last = task } else { dismiss() }
        }
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
        .sheet(item: $editing) { ctx in
            TaskEditor(context: ctx)
                .environmentObject(store)
        }
        .sheet(isPresented: $rescheduling) {
            RescheduleSheet(date: date, repeating: store.task(withId: taskId)?.isRepeating ?? false) { day in
                guard let task = store.task(withId: taskId) else { return }
                Haptics.success()
                store.move(task, from: date, to: day)
                rescheduling = false
                dismiss()
            }
        }
    }

    /// Tall enough for the buttons, plus the steps if there are any.
    private func height(for task: PlanTask) -> CGFloat {
        let steps: CGFloat = task.subtasks.isEmpty ? 0 : 128 + CGFloat(task.subtasks.count) * 44
        let extras: CGFloat = (task.autoStart == true ? 28 : 0) + ((task.tags ?? []).isEmpty ? 0 : 44)
        let worth: CGFloat = store.game?.price(of: task.id) == nil ? 0 : 156
        return min(740, 604 + steps + extras + worth + (gemini.isOn ? 44 : 0))
    }

    private func content(_ task: PlanTask) -> some View {
        let status = store.status(of: task, on: date)
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                topBar(task)
                emblem(task, status: status)
                    .padding(.top, 4)
                Text(task.title)
                    .font(AppFont.display(29))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.top, 18)
                infoCard(task)
                    .padding(.top, 22)
                WorthCard(task: task, date: date, status: status) {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { Navigator.shared.start(GoalRequest()) }
                }
                .padding(.top, 12)
                actions(task, status: status)
                    .padding(.top, 12)
                if task.subtasks.isEmpty {
                    stepField(task)
                        .padding(.top, 14)
                } else {
                    stepsCard(task)
                        .padding(.top, 12)
                }
                breakItDown(task)
                    .padding(.top, 4)
                if !task.notes.isEmpty {
                    MenuCard(padding: 18) {
                        Text(task.notes)
                            .font(.ui(15.5))
                            .foregroundColor(Theme.text.opacity(0.92))
                            .textSelection(.enabled)
                    }
                    .padding(.top, 12)
                }
                Color.clear.frame(height: 14)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { doneBar(task, status: status) }
    }

    /// Always in reach, however long the card is.
    private func doneBar(_ task: PlanTask, status: TaskStatus?) -> some View {
        Button {
            if store.toggleDone(task, on: date) {
                Haptics.success()
                onCelebrate()
                dismiss()
            } else {
                Haptics.light()
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: status == .done ? "arrow.uturn.backward" : "checkmark").font(.system(size: 15, weight: .bold))
                Text(status == .done ? "Not done yet" : "Done").font(.ui(16, .semibold))
            }
            .foregroundColor(Theme.onInverse)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Capsule().fill(Theme.inverse))
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 8)
        .background(
            LinearGradient(stops: [Gradient.Stop(color: Theme.sheet.opacity(0), location: 0), Gradient.Stop(color: Theme.sheet, location: 0.3)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }

    private func topBar(_ task: PlanTask) -> some View {
        HStack {
            Button {
                Haptics.light()
                editing = EditorContext(task: task, isNew: false, date: date)
            } label: {
                Text("Edit")
                    .font(.ui(16.5, .medium))
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 19)
                    .frame(height: 46)
                    .contentShape(Capsule())
                    .liquidGlass(in: Capsule())
            }
            .buttonStyle(GlassPressStyle())
            Spacer()
            CircleIconButton(systemName: "chevron.down", size: 46) { dismiss() }
                .accessibilityLabel("Close")
        }
    }

    private func emblem(_ task: PlanTask, status: TaskStatus?) -> some View {
        Text(task.emoji)
            .font(.system(size: 44))
            .frame(width: 112, height: 112)
            .background(Circle().fill(Color.task(task.color)))
            .overlay(alignment: .bottomTrailing) {
                if status != nil {
                    CheckCircle(status: status, size: 30)
                        .padding(3)
                        .background(Circle().fill(Theme.sheet))
                        .offset(x: 2, y: 2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: status)
            .accessibilityHidden(true)
    }

    private func infoCard(_ task: PlanTask) -> some View {
        MenuCard(padding: 19) {
            Text(Day.fullTitle(date))
                .font(.ui(16.5, .semibold))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            infoLine(task.timeOfDay.icon, whenLine(task))
                .padding(.top, 9)
            MenuDivider()
                .padding(.vertical, 14)
            infoLine("repeat", task.repeatSentence)
            if task.autoStart == true {
                infoLine("play.circle", "Starts its own timer")
                    .padding(.top, 9)
            }
            if let tags = task.tags, !tags.isEmpty {
                FlowLayout(spacing: 7, lineSpacing: 7) {
                    ForEach(tags, id: \.self) { TagChip(name: $0) }
                }
                .padding(.top, 13)
            }
        }
    }

    private func infoLine(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
                .frame(width: 19)
            Text(text)
                .font(.ui(15.5))
        }
        .foregroundColor(Theme.softText)
    }

    private func whenLine(_ task: PlanTask) -> String {
        var parts = [task.timeOfDay.label]
        if let start = task.startMinute { parts.append(Day.timeString(start)) }
        parts.append(Day.longDuration(task.minutes))
        return parts.joined(separator: " · ")
    }

    private func actions(_ task: PlanTask, status: TaskStatus?) -> some View {
        VStack(spacing: 11) {
            HStack(spacing: 11) {
                Menu {
                    ForEach(store.lists) { list in
                        Button("\(list.emoji) \(list.name)") {
                            Haptics.success()
                            store.moveToList(task, from: date, list: list.id)
                            dismiss()
                        }
                    }
                } label: {
                    ActionPill(title: "Move to list", icon: "tray")
                }
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onStart(task) }
                } label: {
                    ActionPill(title: "Start task", icon: "play.circle")
                }
                .buttonStyle(PressableStyle())
            }
            HStack(spacing: 11) {
                Button {
                    Haptics.medium()
                    store.toggleSkip(task, on: date)
                    if status != .skipped { dismiss() }
                } label: {
                    ActionPill(title: status == .skipped ? "Don't skip" : "Skip task", icon: status == .skipped ? "arrow.uturn.backward.circle" : "xmark.circle")
                }
                .buttonStyle(PressableStyle())
                Button {
                    Haptics.light()
                    rescheduling = true
                } label: {
                    ActionPill(title: "Reschedule", icon: "calendar")
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private func stepsCard(_ task: PlanTask) -> some View {
        let done = task.subtasks.filter { store.isSubtaskDone($0, of: task, on: date) }.count
        return MenuCard(padding: 16) {
            HStack {
                Text("Tiny steps")
                    .font(.ui(16.5, .medium))
                    .foregroundColor(Theme.text)
                Spacer()
                Text("\(done)/\(task.subtasks.count)")
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.secondaryText)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: done)
            }
            .padding(.bottom, 4)
            ForEach(task.subtasks) { step in
                let isDone = store.isSubtaskDone(step, of: task, on: date)
                Button {
                    Haptics.selection()
                    store.toggleSubtask(step, of: task, on: date)
                } label: {
                    HStack(spacing: 11) {
                        CheckCircle(status: isDone ? .done : nil, size: 20)
                        Text(step.title)
                            .font(.ui(15.5))
                            .strikethrough(isDone, color: Theme.secondaryText)
                            .foregroundColor(isDone ? Theme.secondaryText : Theme.text)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if let minutes = step.minutes {
                            Text(Day.duration(minutes))
                                .font(.ui(13))
                                .foregroundColor(Theme.secondaryText)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            stepField(task)
                .padding(.top, 6)
            let timed = task.subtasks.filter { ($0.minutes ?? 0) > 0 && !store.isSubtaskDone($0, of: task, on: date) }
            if !timed.isEmpty {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onRunSteps(task, timed) }
                } label: {
                    ActionPill(title: "Time the steps · \(Day.duration(timed.reduce(0) { $0 + ($1.minutes ?? 0) }))", icon: "timer")
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 11)
            }
        }
    }

    private func breakItDown(_ task: PlanTask) -> some View {
        BreakItDownButton(title: task.title, minutes: task.minutes, steps: task.subtasks,
                          onAdd: { steps in change { $0.subtasks += steps } },
                          onUndo: { ids in change { $0.subtasks.removeAll { ids.contains($0.id) } } })
    }

    /// Changes the task as it is now: it may have changed since the button was pressed.
    private func change(_ edit: (inout PlanTask) -> Void) {
        guard var task = store.task(withId: taskId) else { return }
        edit(&task)
        store.update(task)
    }

    private func stepField(_ task: PlanTask) -> some View {
        HStack(spacing: 11) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.hint)
            TextField("", text: $newStep, prompt: Text(task.subtasks.isEmpty ? "Feeling stuck? Add a tiny first step" : "Add a tiny step").foregroundColor(Theme.tertiaryText))
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
                .focused($stepFocused)
                .submitLabel(.next)
                .onSubmit { addStep(to: task) }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
        )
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

// MARK: - Reschedule

struct RescheduleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let date: Date
    let repeating: Bool
    var onPick: (Date) -> Void

    @State private var day: Date

    init(date: Date, repeating: Bool, onPick: @escaping (Date) -> Void) {
        self.date = date
        self.repeating = repeating
        self.onPick = onPick
        _day = State(initialValue: Day.add(1, to: date))
    }

    private var quickDays: [Date] {
        let today = Date()
        let nextWeek = Day.add(7, to: Day.startOfWeek(today))
        var seen: Set<String> = [Day.key(date)]
        return [today, Day.add(1, to: today), Day.add(2, to: today), nextWeek].filter { seen.insert(Day.key($0)).inserted }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Reschedule", canSave: !Day.same(day, date), onClose: { dismiss() }, onSave: { onPick(day) })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickDays, id: \.self) { d in
                        Button {
                            Haptics.selection()
                            onPick(d)
                        } label: {
                            SelectCapsule(title: Day.shortTitle(d), selected: false)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
            MenuCard(padding: 10) {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.accent)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            if repeating {
                Text("Only this day's one moves. The routine stays.")
                    .font(.ui(13.5))
                    .foregroundColor(Theme.secondaryText)
                    .padding(.top, 12)
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.height(540), .large])
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
    }
}

// MARK: - Add or edit (a task on a day, or an item on a list)

/// Everything the add page can hold, whichever of the two it ends up as.
struct EntryDraft {
    enum Place: Hashable {
        case day
        case list(UUID)
    }
    enum Source {
        case new
        case task(PlanTask)
        case item(TodoItem, UUID)
    }

    var source: Source = .new
    var place: Place = .day
    var title = ""
    var emoji = "✨"
    var emojiTouched = false
    var color: Int = Pastel.allCases.randomElement()?.rawValue ?? 0
    /// Nothing until it's chosen: then a task's length is guessed from its title, and an item has none.
    var minutes: Int?
    var notes = ""
    var steps: [Subtask] = []
    // On a day
    var day = Date()
    var timeOfDay: TimeOfDay = .anytime
    var startMinute: Int?
    var repeatDays: [Int] = []
    // On a list
    var priority: Priority = .none
    var tags: [String] = []
    /// Starts the focus timer by itself at the start time.
    var autoStart = false
    /// The goal it's for. Until someone says so here, what's there stays as it is.
    var goal: GoalChoice = .unsaid

    enum GoalChoice: Equatable {
        case unsaid
        case goal(String?)
    }

    init(day: Date, timeOfDay: TimeOfDay = .anytime) {
        self.day = day
        self.timeOfDay = timeOfDay
    }

    init(list: UUID, priority: Priority) {
        place = .list(list)
        self.priority = priority
    }

    init(task: PlanTask, on date: Date) {
        source = .task(task)
        title = task.title
        emoji = task.emoji
        emojiTouched = true
        color = task.color
        minutes = task.minutes
        notes = task.notes
        steps = task.subtasks
        day = date
        timeOfDay = task.timeOfDay
        startMinute = task.startMinute
        repeatDays = task.repeatDays
        tags = task.tags ?? []
        autoStart = task.autoStart == true
    }

    init(item: TodoItem, in list: UUID) {
        source = .item(item, list)
        place = .list(list)
        title = item.title
        emoji = item.emoji
        emojiTouched = true
        minutes = item.minutes
        notes = item.notes ?? ""
        steps = item.subtasks ?? []
        priority = item.priority
        tags = item.tags ?? []
    }

    var isNew: Bool {
        if case .new = source { return true }
        return false
    }
    /// The task this started from, if it already repeats.
    var wasRepeating: Bool {
        if case .task(let task) = source { return task.isRepeating }
        return false
    }
    var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    var taskMinutes: Int { minutes ?? EmojiGuesser.minutes(for: title) }

    /// The draft as a task, keeping whatever the page doesn't show.
    func task() -> PlanTask {
        let key = Day.key(day)
        var t: PlanTask
        if case .task(let old) = source { t = old } else {
            t = PlanTask(title: "", emoji: "", color: color, minutes: 15, timeOfDay: timeOfDay, date: key, startDate: key)
        }
        t.title = cleanTitle
        t.emoji = emoji
        t.color = color
        t.minutes = taskMinutes
        t.notes = notes
        t.subtasks = steps
        t.startMinute = startMinute
        let was = t.timeOfDay
        t.timeOfDay = startMinute.map { TimeOfDay.from(minute: $0) } ?? timeOfDay
        // A hand-picked place only means something in the part of the day where it was picked.
        if startMinute != nil || t.timeOfDay != was { t.order = nil }
        let clean = Tags.clean(tags)
        t.tags = clean.isEmpty ? nil : clean
        t.autoStart = autoStart && startMinute != nil ? true : nil
        t.repeatDays = repeatDays
        if repeatDays.isEmpty {
            t.date = key
        } else {
            t.date = nil
            if !wasRepeating { t.startDate = key }
        }
        return t
    }

    /// The draft as a list item.
    func item() -> TodoItem {
        var i: TodoItem
        if case .item(let old, _) = source { i = old } else { i = TodoItem(title: "", emoji: "") }
        i.title = cleanTitle
        i.emoji = emoji
        i.priority = priority
        i.minutes = minutes
        i.notes = notes.isEmpty ? nil : notes
        i.subtasks = steps.isEmpty ? nil : steps
        let clean = Tags.clean(tags)
        i.tags = clean.isEmpty ? nil : clean
        return i
    }
}

extension AppStore {
    /// Saves the draft where it belongs now. Moved from a list to a day or back, its price and its goal go along.
    func save(_ draft: EntryDraft) {
        let id: UUID
        switch (draft.source, draft.place) {
        case (.new, .day):
            let task = draft.task()
            add(task)
            id = task.id
        case (.new, .list(let list)):
            let item = draft.item()
            addItem(item, to: list)
            id = item.id
        case (.task(let old), .day):
            update(draft.task())
            id = old.id
        case (.task(let old), .list(let list)):
            let item = draft.item()
            addItem(item, to: list, like: old.id)
            delete(old, onlyOn: nil)
            id = item.id
        case (.item(let old, let from), .list(let list)):
            updateItem(draft.item(), from: from, to: list)
            id = old.id
        case (.item(let old, let from), .day):
            let task = draft.task()
            add(task, like: old.id)
            deleteItem(old.id, in: from)
            id = task.id
        }
        if case .goal(let goal) = draft.goal { setGoal(goal, for: id) }
    }
}

struct EditorContext: Identifiable {
    let id = UUID()
    var draft: EntryDraft

    init(draft: EntryDraft) { self.draft = draft }
    init(task: PlanTask, isNew: Bool, date: Date) { draft = EntryDraft(task: task, on: date) }
}

struct TaskEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private enum Row { case look, day, time, duration, repeats }

    private let original: EntryDraft
    private let onDate: Date
    private let durations = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    @State private var draft: EntryDraft
    @State private var open: Row?
    @State private var customDays: Set<Int>
    @State private var repeatMode: RepeatMode
    @State private var newStep = ""
    @State private var newTag = ""
    @State private var confirmDelete = false
    /// The goal Orbit thinks it's for.
    @State private var likely: String?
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
            case .custom: return "Some days"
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

    init(context: EditorContext) {
        let d = context.draft
        original = d
        onDate = d.day
        _draft = State(initialValue: d)
        _repeatMode = State(initialValue: RepeatMode.from(d.repeatDays))
        _customDays = State(initialValue: Set(d.repeatDays.isEmpty ? [Day.weekday(d.day)] : d.repeatDays))
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: draft.isNew ? "Add task" : "Edit task", canSave: !draft.cleanTitle.isEmpty, onClose: { dismiss() }, onSave: save)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    titleCard
                    detailsCard
                    stepsCard
                    tagsCard
                    notesCard
                    if !draft.isNew { deleteButton }
                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Theme.sheet)
        .onAppear {
            if draft.isNew && draft.title.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true }
            }
        }
        .onChange(of: draft.title) { value in
            if !draft.emojiTouched { draft.emoji = EmojiGuesser.emoji(for: value, fallback: "✨") }
        }
    }

    private func toggle(_ row: Row) {
        titleFocused = false
        open = open == row ? nil : row
    }

    // MARK: Title, emoji and colour

    private var titleCard: some View {
        MenuCard {
            HStack(spacing: 12) {
                TextField("", text: $draft.title, prompt: Text("What's the task?").foregroundColor(Theme.tertiaryText), axis: .vertical)
                    .font(AppFont.display(21))
                    .foregroundColor(Theme.text)
                    .lineLimit(1...3)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onChange(of: draft.title) { value in
                        // Return means done here, not a new line.
                        if value.contains("\n") {
                            draft.title = value.replacingOccurrences(of: "\n", with: "")
                            titleFocused = false
                        }
                    }
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) { toggle(.look) }
                } label: {
                    EmojiBadge(emoji: draft.emoji, color: Color.task(draft.color), size: 44)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "pencil")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(Theme.text)
                                .frame(width: 21, height: 21)
                                .background(Circle().fill(open == .look ? Theme.accent : Theme.pillStrong))
                                .overlay(Circle().stroke(Theme.menuCard, lineWidth: 2))
                                .offset(x: 5, y: 4)
                        }
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Emoji and colour")
            }
            .padding(.leading, 20)
            .padding(.trailing, 17)
            .padding(.vertical, 12)
            .frame(minHeight: 68)
            if open == .look {
                VStack(spacing: 14) {
                    if draft.place == .day { colors }
                    emojis
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
    }

    private var colors: some View {
        HStack(spacing: 0) {
            ForEach(Pastel.allCases) { pastel in
                Button {
                    Haptics.selection()
                    draft.color = pastel.rawValue
                } label: {
                    Circle()
                        .fill(pastel.color)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Circle()
                                .stroke(Theme.text, lineWidth: draft.color == pastel.rawValue ? 2.2 : 0)
                                .padding(-3.5)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ColorPicker("Any colour", selection: anyColor, supportsOpacity: false)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
    }

    private var anyColor: Binding<Color> {
        Binding(get: { Color.task(draft.color) }, set: { draft.color = $0.taskColor })
    }

    private var emojis: some View {
        EmojiPicker(value: draft.emoji) { emoji in
            draft.emoji = emoji
            draft.emojiTouched = true
        }
    }

    // MARK: Where, when and how long

    private var detailsCard: some View {
        MenuCard {
            if !original.wasRepeating {
                placeRow
                MenuDivider()
            }
            if draft.place == .day {
                if repeatMode == .once || !original.wasRepeating {
                    dayRow
                    MenuDivider()
                }
                timeRow
                MenuDivider()
                durationRow
                MenuDivider()
                repeatRow
            } else {
                priorityRow
                MenuDivider()
                durationRow
            }
            if !(store.game?.openGoals ?? []).isEmpty {
                MenuDivider()
                goalRow
            }
        }
    }

    /// What was picked here, or the goal it already has.
    private var goal: String? {
        if case .goal(let id) = draft.goal { return id }
        switch original.source {
        case .new: return nil
        case .task(let task): return store.goal(of: task.id)?.id
        case .item(let item, _): return store.goal(of: item.id)?.id
        }
    }

    private var goalRow: some View {
        let now = store.game?.goal(goal), maybe = goal == nil && draft.goal == .unsaid ? store.game?.goal(likely) : nil
        return VStack(alignment: .leading, spacing: 0) {
            MenuRowLabel(title: "Goal") {
                GoalMenu(goal: goal, onPick: { draft.goal = .goal($0) }, onNew: nil) {
                    ValuePill(icon: "flag", text: now?.title ?? "None")
                }
                .accessibilityLabel("Goal, \(now?.title ?? "none")")
            }
            if let maybe = maybe {
                Button {
                    Haptics.success()
                    withAnimation(.easeInOut(duration: 0.2)) { draft.goal = .goal(maybe.id) }
                } label: {
                    Text("For \(maybe.name)?")
                        .font(.ui(14, .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Capsule().strokeBorder(Theme.hint, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .task(id: draft.title) {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            likely = await store.look(at: draft.cleanTitle, minutes: draft.taskMinutes).goal
        }
    }

    private var placeName: String {
        if case .list(let id) = draft.place { return store.list(withId: id)?.name ?? "To-do" }
        return "My day"
    }

    private var placeRow: some View {
        MenuRowLabel(title: "Where") {
            Menu {
                Button { choose(.day) } label: { Label("My day", systemImage: draft.place == .day ? "checkmark" : "calendar") }
                Divider()
                ForEach(store.lists) { list in
                    Button { choose(.list(list.id)) } label: {
                        if draft.place == .list(list.id) { Label(list.name, systemImage: "checkmark") } else { Text("\(list.emoji) \(list.name)") }
                    }
                }
            } label: {
                ValuePill(text: placeName)
            }
            .accessibilityLabel("Where, \(placeName)")
        }
    }

    private func choose(_ place: EntryDraft.Place) {
        Haptics.selection()
        withAnimation(.easeInOut(duration: 0.2)) {
            open = nil
            draft.place = place
        }
    }

    private var priorityRow: some View {
        MenuRowLabel(title: "Priority") {
            Menu {
                ForEach(Priority.allCases) { p in
                    Button {
                        Haptics.selection()
                        draft.priority = p
                    } label: {
                        Label(p.name, systemImage: draft.priority == p ? "checkmark" : (p.symbol ?? "minus"))
                    }
                }
            } label: {
                ValuePill(text: draft.priority.name)
            }
            .accessibilityLabel("Priority, \(draft.priority.name)")
        }
    }

    private var dayRow: some View {
        MenuRow(title: repeatMode == .once ? "Day" : "Starts", icon: "calendar", value: Day.shortTitle(draft.day), open: open == .day) { toggle(.day) } choices: {
            DatePicker("Day", selection: $draft.day, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(Theme.accent)
        }
    }

    private var timeRow: some View {
        MenuRow(title: "Time",
                icon: draft.startMinute == nil ? draft.timeOfDay.icon : "clock",
                value: draft.startMinute.map { Day.timeString($0) } ?? draft.timeOfDay.label,
                open: open == .time) { toggle(.time) } choices: {
            VStack(alignment: .leading, spacing: 14) {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(TimeOfDay.allCases) { tod in
                        Button {
                            Haptics.selection()
                            pick(tod)
                        } label: {
                            SelectCapsule(title: tod.label, selected: draft.timeOfDay == tod)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                Toggle(isOn: Binding(get: { draft.startMinute != nil }, set: { on in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        draft.startMinute = on ? draft.timeOfDay.defaultStartMinute : nil
                        if let minute = draft.startMinute { draft.timeOfDay = TimeOfDay.from(minute: minute) }
                    }
                })) {
                    Text("Start at an exact time")
                        .font(.ui(15.5))
                        .foregroundColor(Theme.text)
                }
                .tint(Theme.accent)
                if draft.startMinute != nil {
                    DatePicker("Start time", selection: startTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                        .clipped()
                    Toggle(isOn: $draft.autoStart) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start the timer by itself")
                                .font(.ui(15.5))
                                .foregroundColor(Theme.text)
                            Text("Runs when it's due. If Orbit is closed, a reminder opens it.")
                                .font(.ui(12.5))
                                .foregroundColor(Theme.secondaryText)
                        }
                    }
                    .tint(Theme.accent)
                }
            }
        }
    }

    private var startTime: Binding<Date> {
        Binding(get: { Day.date(onDate, minute: draft.startMinute ?? draft.timeOfDay.defaultStartMinute) },
                set: { value in
                    let minute = Day.minuteOfDay(value)
                    draft.startMinute = minute
                    draft.timeOfDay = TimeOfDay.from(minute: minute)
                })
    }

    private func pick(_ tod: TimeOfDay) {
        withAnimation(.easeInOut(duration: 0.2)) {
            draft.timeOfDay = tod
            if tod == .anytime {
                draft.startMinute = nil
            } else if draft.startMinute != nil {
                draft.startMinute = tod.defaultStartMinute
            }
        }
    }

    private var durationRow: some View {
        let onList = draft.place != .day
        let value = onList ? (draft.minutes.map { Day.duration($0) } ?? "Any") : Day.duration(draft.taskMinutes)
        return MenuRow(title: "Duration", icon: "clock", value: value, open: open == .duration) { toggle(.duration) } choices: {
            VStack(alignment: .leading, spacing: 14) {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    if onList {
                        Button {
                            Haptics.selection()
                            draft.minutes = nil
                        } label: {
                            SelectCapsule(title: "Any", selected: draft.minutes == nil)
                        }
                        .buttonStyle(PressableStyle())
                    }
                    ForEach(durations, id: \.self) { m in
                        Button {
                            Haptics.selection()
                            draft.minutes = m
                        } label: {
                            SelectCapsule(title: Day.duration(m), selected: (onList ? draft.minutes : draft.taskMinutes) == m)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                if !onList || draft.minutes != nil {
                    Stepper(value: Binding(get: { draft.taskMinutes }, set: { draft.minutes = $0 }), in: 1...600, step: 5) {
                        Text("Fine-tune")
                            .font(.ui(15.5))
                            .foregroundColor(Theme.secondaryText)
                    }
                }
            }
        }
    }

    private var repeatRow: some View {
        MenuRow(title: "Repeat", icon: "repeat", value: repeatValue, open: open == .repeats) { toggle(.repeats) } choices: {
            VStack(alignment: .leading, spacing: 14) {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(RepeatMode.allCases) { mode in
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                repeatMode = mode
                                applyRepeat()
                            }
                        } label: {
                            SelectCapsule(title: mode.title, selected: repeatMode == mode)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                if repeatMode == .custom {
                    HStack(spacing: 0) {
                        ForEach(1...7, id: \.self) { weekday in
                            Button {
                                Haptics.selection()
                                if customDays.contains(weekday) {
                                    if customDays.count > 1 { customDays.remove(weekday) }
                                } else {
                                    customDays.insert(weekday)
                                }
                                applyRepeat()
                            } label: {
                                Text(Calendar.current.veryShortWeekdaySymbols[weekday - 1])
                                    .font(.ui(14, .semibold))
                                    .foregroundColor(Theme.text)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(customDays.contains(weekday) ? Theme.chipSelected : Theme.chip))
                                    .overlay(Circle().stroke(customDays.contains(weekday) ? Theme.hint : Theme.chipBorder, lineWidth: 1))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                        }
                    }
                }
            }
        }
    }

    private var repeatValue: String {
        if repeatMode != .custom { return repeatMode.title }
        let symbols = Calendar.current.shortWeekdaySymbols
        if customDays.count > 3 { return "\(customDays.count) days a week" }
        return customDays.sorted().map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    private func applyRepeat() {
        switch repeatMode {
        case .once: draft.repeatDays = []
        case .daily: draft.repeatDays = [1, 2, 3, 4, 5, 6, 7]
        case .weekdays: draft.repeatDays = [2, 3, 4, 5, 6]
        case .weekends: draft.repeatDays = [1, 7]
        case .custom: draft.repeatDays = customDays.sorted()
        }
    }

    // MARK: Steps, notes, delete

    private var stepsCard: some View {
        MenuCard(padding: 16) {
            Text("Tiny steps")
                .font(.ui(16.5, .medium))
                .foregroundColor(Theme.text)
                .padding(.leading, 2)
                .padding(.bottom, 12)
            StepsField(steps: $draft.steps, draft: $newStep)
            BreakItDownButton(title: draft.title, minutes: draft.minutes, steps: draft.steps,
                              onAdd: { draft.steps += $0 },
                              onUndo: { ids in draft.steps.removeAll { ids.contains($0.id) } })
                .padding(.top, 6)
        }
    }

    private var tagsCard: some View {
        MenuCard(padding: 16) {
            TagsField(tags: $draft.tags, draft: $newTag, known: store.tags)
        }
    }

    private var notesCard: some View {
        MenuCard {
            ZStack(alignment: .topLeading) {
                if draft.notes.isEmpty {
                    Text("Anything to remember?")
                        .font(.ui(16))
                        .foregroundColor(Theme.tertiaryText)
                        .padding(.horizontal, 19)
                        .padding(.top, 19)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $draft.notes)
                    .scrollContentBackground(.hidden)
                    .font(.ui(16))
                    .foregroundColor(Theme.text)
                    .frame(minHeight: 96)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .accessibilityLabel("Notes")
            }
        }
    }

    private var deleteButton: some View {
        Button {
            Haptics.light()
            confirmDelete = true
        } label: {
            Text("Delete task")
                .font(.ui(16.5, .medium))
                .foregroundColor(Theme.danger)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.menuCard))
        }
        .buttonStyle(PressableStyle())
        .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
            switch original.source {
            case .task(let task) where task.isRepeating:
                Button("Remove from this day only") { remove { store.delete(task, onlyOn: onDate) } }
                Button("Delete from every day", role: .destructive) { remove { store.delete(task, onlyOn: nil) } }
            case .task(let task):
                Button("Delete", role: .destructive) { remove { store.delete(task, onlyOn: nil) } }
            case .item(let item, let list):
                Button("Delete", role: .destructive) { remove { store.deleteItem(item.id, in: list) } }
            case .new:
                EmptyView()
            }
        }
    }

    private func remove(_ action: () -> Void) {
        action()
        dismiss()
    }

    private func save() {
        guard !draft.cleanTitle.isEmpty else { return }
        // A step that was typed but not added yet still counts.
        let step = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        if !step.isEmpty { draft.steps.append(Subtask(title: step)) }
        draft.tags.append(newTag)
        store.save(draft)
        Haptics.success()
        dismiss()
    }
}

extension Priority {
    var name: String { self == .none ? "No priority" : rawValue.capitalized }
}
