import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

struct DetailContext: Identifiable {
    let id = UUID()
    let taskId: UUID
    let date: Date
}

struct DayView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var cloud: SyncEngine
    @Binding var selectedDate: Date
    var onPlanner: () -> Void
    /// Points the timer at a task, and starts it if asked to.
    var onFocus: (PlanTask, Bool) -> Void
    var onRunSteps: (PlanTask, [Subtask]) -> Void
    var onGoToTab: (MainTab) -> Void

    @State private var mode: PlanMode = Demo.planMode
    @ObservedObject private var phone = PhoneCalendars.shared
    @ObservedObject private var gemini = Gemini.shared
    @State private var collapsed: Set<TimeOfDay> = []
    @State private var editor: EditorContext?
    @State private var quickAdd: QuickAddContext?
    @State private var detail: DetailContext?
    @ObservedObject private var nav = Navigator.shared
    /// This page is on the screen, so a sheet can open from it.
    @State private var shown = false
    @State private var showDatePicker = false
    @State private var showMood = false
    @State private var confetti = 0
    @State private var reviewing = false
    /// Shows only the tasks with this tag.
    @State private var tagFilter: String?
    /// A routine task dropped on another time: just today, or every time?
    @State private var retime: Retime?
    @StateObject private var drag = PlanDrag()
    @StateObject private var settling = Settling()
    @State private var doneFolded = false
    @State private var openDone: Set<TimeOfDay> = []

    private struct Retime {
        let task: PlanTask
        let spot: Arrange.Spot
        let date: Date
    }

    var body: some View {
        if #available(iOS 26.0, *), NativeBar.isOn {
            NavigationStack {
                page
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { buttons }
            }
        } else {
            page
        }
    }

    private var page: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        titleRow.padding(.top, 14)
                        switch mode {
                        case .day:
                            WeekStrip(selected: $selectedDate, drag: drag, onDrop: move)
                                .padding(.top, 13)
                                .padding(.horizontal, -8)
                            progressRow.padding(.top, 10)
                            askClaude
                            checkIn
                            leftovers
                            tips.padding(.top, 12)
                            sections.padding(.top, 28)
                        case .week:
                            tagLine.padding(.top, 14)
                            WeekView(date: selectedDate, tag: tagFilter, drag: drag, actions: actions)
                                .padding(.top, 14)
                                .modifier(SideSwipe(onSwipe: step))
                        case .month:
                            tagLine.padding(.top, 14)
                            MonthView(selected: $selectedDate, tag: tagFilter, drag: drag, actions: actions)
                                .padding(.top, 14)
                                .modifier(SideSwipe(onSwipe: step))
                        }
                        Color.clear.frame(height: NativeBar.room(120))
                    }
                    .padding(.horizontal, 20)
                }
                .pinnedHeader {
                    header.padding(.horizontal, 20)
                }
                .onAppear { runDemoHook(proxy) }
                .onChange(of: mode) { mode in
                    // A week starts at today when that's further down.
                    guard mode == .week, Day.weekday(Day.startOfWeek(Date())) != Day.weekday(Date()) else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(Day.key(Date()), anchor: UnitPoint(x: 0.5, y: 0.16)) }
                    }
                }
            }
            TopFade(header: 44)
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onReceive(Router.shared.$link) { if shown { open($0) } }
        .onAppear {
            shown = true
            open(Router.shared.link)
        }
        .onDisappear { shown = false }
        .sheet(item: $detail) { ctx in
            TaskDetailSheet(taskId: ctx.taskId,
                            date: ctx.date,
                            onCelebrate: { confetti += 1 },
                            onStart: { onFocus($0, true) },
                            onRunSteps: onRunSteps)
                .environmentObject(store)
        }
        .sheet(item: $editor) { ctx in
            TaskEditor(context: ctx)
                .environmentObject(store)
        }
        .sheet(item: $quickAdd) { ctx in
            QuickAddBar(context: ctx) { draft in
                quickAdd = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { editor = EditorContext(draft: draft) }
            }
            .environmentObject(store)
        }
        .modifier(SettingsDoor(tab: .day))
        .sheet(isPresented: $showDatePicker) {
            DatePickerSheet(date: $selectedDate)
        }
        .sheet(isPresented: $reviewing) {
            LeftoversSheet { confetti += 1 }
                .environmentObject(store)
        }
        .confirmationDialog(retimeTitle, isPresented: Binding(get: { retime != nil }, set: { if !$0 { retime = nil } }), titleVisibility: .visible) {
            Button("Just this day") { finishRetime(onlyThis: true) }
            Button("Every time it repeats") { finishRetime(onlyThis: false) }
            Button("Cancel", role: .cancel) { retime = nil }
        }
        .sheet(isPresented: $showMood) {
            MoodSheet(date: Date(), existing: store.mood(on: Date()))
                .environmentObject(store)
        }
    }

    /// Opens the task or the add bar that a widget, the Lock Screen or Siri asked for.
    private func open(_ link: OrbitLink?) {
        switch link {
        case .some(.task(let id, let day)):
            if let task = UUID(uuidString: id).flatMap({ store.task(withId: $0) }) {
                detail = DetailContext(taskId: task.id, date: Day.date(fromKey: day) ?? Date())
            }
        case .some(.add):
            quickAdd = QuickAddContext(draft: EntryDraft(day: Date()))
        default:
            return
        }
        mode = .day
        DispatchQueue.main.async { Router.shared.link = nil }
    }

    // MARK: Header

    @available(iOS 26.0, *)
    @ToolbarContentBuilder private var buttons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { badges.fixedSize() }
            .sharedBackgroundVisibility(.hidden)
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu { menu } label: { Image(systemName: "ellipsis") }
                .tint(Theme.text)
                .accessibilityLabel("More")
            Button(action: addTask) { Image(systemName: "plus") }
                .tint(Theme.text)
                .accessibilityLabel("Add")
        }
    }

    private var header: some View {
        HStack {
            badges
            Spacer()
            MenuPlusCapsule(menu: { menu }, onPlus: addTask)
        }
        .frame(height: 44)
    }

    private var badges: some View {
        HStack(spacing: 12) {
            StreakBadges(streak: store.currentStreak, gems: store.gems)
            if cloud.isOn || cloud.isFailed {
                Button {
                    nav.settings = .day
                } label: {
                    SyncBadge(state: cloud.state)
                }
            }
        }
    }

    private func addTask() {
        Haptics.light()
        quickAdd = QuickAddContext(draft: EntryDraft(day: selectedDate))
    }

    @ViewBuilder private var menu: some View {
        Button { onPlanner() } label: { Label("Brain dump", systemImage: "sparkles") }
        Button { showMood = true } label: { Label("Daily reflection", systemImage: "face.smiling") }
        if let today = store.game?.today, !today.score.resting {
            if !today.score.isGood && !today.cut {
                Button {
                    store.play(.cut(day: today.score.day))
                    nav.say("Today's bar is a third lower. The Planet tab has one small thing to start with.")
                } label: { Label("Too much today", systemImage: "arrow.down.right.circle") }
            }
            if !today.more {
                Button {
                    store.play(.more(day: today.score.day))
                    nav.say("There's a challenge for you on the Planet tab")
                } label: { Label("Give me more", systemImage: "arrow.up.right.circle") }
            }
        }
        Button {
            store.updateSettings { $0.showCompleted.toggle() }
        } label: {
            Label(store.settings.showCompleted ? "Hide finished tasks" : "Show finished tasks",
                  systemImage: store.settings.showCompleted ? "eye.slash" : "eye")
        }
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                store.updateSettings { $0.groupRoutines.toggle() }
            }
        } label: {
            Label(store.settings.groupRoutines ? "Show every repeating task" : "Group into routines",
                  systemImage: store.settings.groupRoutines ? "list.bullet" : "square.stack.3d.up")
        }
        if !store.tags.isEmpty {
            Menu {
                if tagFilter != nil { Button("Everything") { setFilter(nil) } }
                ForEach(store.tags.prefix(20), id: \.self) { tag in
                    Button { setFilter(tag) } label: {
                        if tagFilter == tag { Label("#\(tag)", systemImage: "checkmark") } else { Text("#\(tag)") }
                    }
                }
            } label: { Label("Show only a tag", systemImage: "number") }
        }
        if !Day.isToday(selectedDate) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { selectedDate = Date() }
            } label: { Label("Go to today", systemImage: "arrow.uturn.backward") }
        }
        Divider()
        Button { nav.settings = .day } label: { Label("Settings", systemImage: "gearshape") }
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AppFont.display(31))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .id(title)
                    .transition(.opacity.combined(with: .offset(y: 6)))
                HStack(spacing: 6) {
                    Button {
                        showDatePicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Text(monthTitle)
                                .font(.ui(12.5, .medium))
                                .tracking(0.8)
                                .fixedSize()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(Theme.secondaryText)
                        .frame(height: 26)
                        .contentShape(Rectangle())
                    }
                    .accessibilityHint("Picks a day")
                    if mode != .day {
                        arrow("chevron.left", -1, "Previous \(mode.rawValue)")
                        arrow("chevron.right", 1, "Next \(mode.rawValue)")
                    }
                }
            }
            Spacer(minLength: 0)
            PlanModeSwitch(mode: $mode)
        }
    }

    private func arrow(_ symbol: String, _ by: Int, _ label: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.25)) { step(by) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.softText)
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func step(_ by: Int) { selectedDate = mode.step(by, from: selectedDate) }

    private var actions: PlanActions {
        PlanActions(openDay: { day in
                        Haptics.light()
                        selectedDate = day
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) { mode = .day }
                    },
                    openTask: { detail = DetailContext(taskId: $0.id, date: $1) },
                    check: { check($0, on: $1) },
                    move: move,
                    add: addFromCalendar)
    }

    /// Drops a task on another day. From the week or the month, it comes from the day it was picked up on.
    private func move(_ task: PlanTask, to day: Date) {
        Haptics.success()
        withAnimation(.easeInOut(duration: 0.25)) { store.move(task, from: drag.day ?? selectedDate, to: day) }
        drag.day = nil
    }

    private func addFromCalendar(_ task: PlanTask) {
        withAnimation(.easeInOut(duration: 0.25)) { store.add(task) }
    }

    private var title: String {
        switch mode {
        case .day: return weekdayTitle
        case .week:
            let start = Day.startOfWeek(selectedDate)
            let f = DateIntervalFormatter()
            f.dateTemplate = "dMMM"
            return f.string(from: start, to: Day.add(6, to: start))
        case .month:
            let f = DateFormatter()
            f.dateFormat = "LLLL"
            return f.string(from: selectedDate)
        }
    }

    private var weekdayTitle: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE"
        return f.string(from: selectedDate)
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.dateFormat = "MMM yyyy"
        return f.string(from: selectedDate).uppercased()
    }

    @ViewBuilder private var progressRow: some View {
        let p = store.dayProgress(on: selectedDate)
        if p.total > 0 || !Day.isToday(selectedDate) {
            HStack(spacing: 12) {
                if p.total > 0 {
                    ProgressCapsule(fraction: Double(p.done + p.skipped) / Double(max(1, p.total)), height: 5)
                        .frame(maxWidth: Day.isToday(selectedDate) ? 72 : 110)
                    Text(progressText(p.done, p.skipped, p.total))
                        .font(.ui(12.5, .medium))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: p.done + p.skipped)
                }
                Spacer()
                if !Day.isToday(selectedDate) {
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.25)) { selectedDate = Date() }
                    } label: {
                        Text("Today")
                            .font(.ui(13, .semibold))
                            .foregroundColor(Theme.text)
                            .padding(.horizontal, 13)
                            .frame(height: 28)
                            .liquidGlass(in: Capsule())
                    }
                } else if let score = store.game?.today.score {
                    pointsButton(score)
                }
            }
        }
    }

    /// How close today is to a good day.
    private func pointsButton(_ score: GameView.Score) -> some View {
        Button {
            Haptics.selection()
            nav.go(.planet)
        } label: {
            HStack(spacing: 7) {
                GoalRing(fraction: score.big ? 1 : Double(score.points) / Double(max(1, score.bar)), size: 20, width: 3.5)
                Text(score.big ? "Big day" : score.isGood ? "\(score.points) ✨" : "\(score.points) of \(score.bar)")
                    .font(.ui(12.5, .semibold))
                    .foregroundColor(Theme.text)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(score.points) of \(score.bar) points today")
        .accessibilityHint("Opens your planet")
    }

    /// New tasks only have a guess for a price until Claude has looked at them. Gemini could make a better guess right away:
    /// it asks once, because that sends their names to Google.
    @ViewBuilder private var askClaude: some View {
        let n = store.game?.unpriced.count ?? 0
        if n > 0 && gemini.isOn && store.settings.geminiPoints.isEmpty && Day.isToday(selectedDate) {
            Panel(spacing: 8) {
                Text("Points for new tasks").font(.ui(15.5, .semibold)).foregroundColor(Theme.text)
                PanelText("Gemini can guess them right away, until Claude has looked. Google then gets the name and length of each new task, and Claude's short guide to your prices.")
                HStack(spacing: 9) {
                    PanelButton(title: "Let it guess", strong: true) { decidePoints("yes") }
                    PanelButton(title: "No thanks") { decidePoints("no") }
                }
                .padding(.top, 4)
            }
            .padding(.top, 14)
            .transition(.opacity)
        }
        if n > 0 && cloud.isOn && Day.isToday(selectedDate) {
            Button {
                Haptics.light()
                ClaudeLink.ask(ClaudeLink.prices, cloud: cloud) { nav.say($0) }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold))
                    Text("Ask Claude for points").font(.ui(13.5, .semibold))
                    Text("\(n)")
                        .font(.ui(12, .bold))
                        .monospacedDigit()
                        .foregroundColor(Theme.pillText)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Circle().fill(Theme.chipSelected))
                }
                .foregroundColor(Theme.hint)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 6)
            .accessibilityLabel("Ask Claude for the points of \(n) new tasks")
        }
    }

    private func decidePoints(_ answer: String) {
        withAnimation(.easeInOut(duration: 0.25)) { store.updateSettings { $0.geminiPoints = answer } }
        RoughPricing.shared.look(store)
    }

    /// Last night's card from Claude, until it's been read.
    @ViewBuilder private var checkIn: some View {
        if Day.isToday(selectedDate), let note = store.game?.checkIn, note.kind != "plain", !store.hasSeen("note/\(note.day)") {
            CheckInCard(note: note, onDay: true)
                .padding(.top, 14)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
    }

    private func progressText(_ done: Int, _ skipped: Int, _ total: Int) -> String {
        if done + skipped == total && total > 0 { return "All wrapped up ✨" }
        if skipped > 0 { return "\(done) of \(total) done · \(skipped) skipped" }
        return "\(done) of \(total) done"
    }

    // MARK: Left from earlier

    @ViewBuilder private var leftovers: some View {
        let items = store.leftovers
        if Day.isToday(selectedDate), !items.isEmpty, store.settings.leftoversLater != Day.key(Date()) {
            LeftoversCard(items: items, onReview: { reviewing = true }, onLater: {
                withAnimation(.easeInOut(duration: 0.25)) { store.updateSettings { $0.leftoversLater = Day.key(Date()) } }
            })
            .padding(.top, 16)
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
    }

    private func setFilter(_ tag: String?) {
        Haptics.selection()
        withAnimation(.easeInOut(duration: 0.25)) { tagFilter = tag }
    }

    // MARK: Tips

    private struct Tip: Identifiable {
        let id: String
        let title: String
        let icon: String
        let color: Color
    }

    private var activeTips: [Tip] {
        var all: [Tip] = []
        let status = store.notificationStatus
        if status != .authorized && status != .provisional && status != .ephemeral {
            all.append(Tip(id: "reminders", title: "Turn on reminders", icon: "bell", color: Color(hex: 0xF1F1FA)))
        }
        all.append(Tip(id: "braindump", title: "Brain dump your mind", icon: "sparkles", color: Color(hex: 0xE8E3FB)))
        all.append(Tip(id: "focus", title: "Try a focus timer", icon: "timer", color: Color(hex: 0xE5E98C)))
        all.append(Tip(id: "mood", title: "Check in with yourself", icon: "face.smiling", color: Color(hex: 0xF6D9CB)))
        return all.filter { !store.data.dismissedTips.contains($0.id) }
    }

    @ViewBuilder private var tips: some View {
        let list = activeTips
        if !list.isEmpty && Day.isToday(selectedDate) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(list) { tip in
                        TipCard(title: tip.title, icon: tip.icon, color: tip.color,
                                onTap: { runTip(tip.id) },
                                onClose: { withAnimation(.easeInOut(duration: 0.25)) { store.dismissTip(tip.id) } })
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }

    private func runTip(_ id: String) {
        switch id {
        case "reminders":
            NotificationManager.shared.requestPermission { granted in
                store.updateSettings { $0.notifications = granted }
                store.refreshNotificationStatus()
                if !granted, let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        case "braindump":
            onPlanner()
        case "focus":
            onGoToTab(.focus)
        case "mood":
            showMood = true
        default:
            break
        }
    }

    // MARK: Sections

    @ViewBuilder private var tagLine: some View {
        if let tag = tagFilter {
            HStack(spacing: 10) {
                Text("Only")
                    .font(.ui(14))
                    .foregroundColor(Theme.secondaryText)
                TagChip(name: tag) { setFilter(nil) }
            }
        }
    }

    private var sections: some View {
        let tasks = TimeOfDay.allCases.flatMap { store.tasks(on: selectedDate, in: $0) }.filter { task in
            tagFilter.map { tag in (task.tags ?? []).contains { $0.lowercased() == tag.lowercased() } } ?? true
        }
        let status = { (task: PlanTask) in store.status(of: task, on: selectedDate) }
        let held = settling.waiting(in: "\(Day.key(selectedDate)) \(tagFilter ?? "")", Set(tasks.filter { status($0) != nil }.map { $0.id.uuidString }))
        let day = Routines.day(tasks, grouping: store.settings.groupRoutines && tagFilter == nil, held: held, status: status)
        return VStack(alignment: .leading, spacing: 16) {
            tagLine
            ForEach(day.parts) { part in
                section(part).id(part.tod)
            }
            if store.settings.showCompleted && !day.done.isEmpty {
                doneSection(day.done)
                    .id("done")
                    .transition(.opacity)
            }
        }
    }

    private func section(_ part: Routines.Part) -> some View {
        let tod = part.tod
        let here = (part.routineHere + part.rest).sorted(by: PlanTask.ordering)
        let isCollapsed = collapsed.contains(tod)
        let upNext = store.upNextTaskId(on: selectedDate)
        let events = tagFilter == nil ? phone.events(on: selectedDate).filter { $0.timeOfDay == tod } : []
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    if isCollapsed { collapsed.remove(tod) } else { collapsed.insert(tod) }
                }
            } label: {
                Pill(tod: tod, count: part.left, expanded: !isCollapsed, large: true)
            }
            .buttonStyle(PressableStyle())
            .gapLine(drag.gap, anchor: "top-\(tod.rawValue)")
            .onDrop(of: [.text], delegate: gapDrop("top-\(tod.rawValue)", tod, height: 0) { _ in ([], here) })
            if !isCollapsed {
                routineGroup(part, upNext: upNext)
                ForEach(PlanEntry.mix(part.rest, events)) { entry in
                    Group {
                        switch entry {
                        case .task(let task): row(task, upNext: upNext == task.id, in: here)
                        case .event(let event): EventCard(event: event, day: selectedDate, onTask: addFromCalendar)
                        }
                    }
                    .transition(Settling.leaving)
                }
                DashedSlot(placeholder: tod.placeholder) {
                    Haptics.light()
                    quickAdd = QuickAddContext(draft: EntryDraft(day: selectedDate, timeOfDay: tod))
                }
                .gapLine(drag.gap, anchor: "end-\(tod.rawValue)")
                .onDrop(of: [.text], delegate: gapDrop("end-\(tod.rawValue)", tod, height: 1000) { _ in (here, []) })
            }
        }
    }

    /// The repeating tasks of one part of the day, folded into a single card until you open it.
    @ViewBuilder private func routineGroup(_ part: Routines.Part, upNext: UUID?) -> some View {
        if !part.routineHere.isEmpty {
            let open = Routines.isOpen(store.settings.openRoutines, part.tod)
            let progress = Routines.progress(part.routine, upNext: upNext) { store.status(of: $0, on: selectedDate) }
            RoutineCard(tod: part.tod,
                        progress: progress,
                        left: part.routine.filter { store.status(of: $0, on: selectedDate) == nil },
                        open: open,
                        upNext: part.routine.contains { $0.id == upNext }) {
                Haptics.selection()
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { store.toggleRoutine(part.tod) }
            }
            .transition(.opacity)
            if open {
                RoutineList {
                    ForEach(part.routineHere) { task in
                        row(task, upNext: upNext == task.id, in: part.routineHere)
                            .transition(Settling.leaving)
                    }
                }
            }
        }
    }

    // MARK: Done

    /// What's finished on this day, out of the way of what isn't.
    private func doneSection(_ done: Routines.Done) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { doneFolded.toggle() }
            } label: {
                Pill(done: done.title, expanded: !doneFolded)
            }
            .buttonStyle(PressableStyle())
            if !doneFolded {
                ForEach(done.routines) { routine in
                    doneRoutine(routine).transition(Settling.arriving)
                }
                ForEach(done.tasks) { task in
                    doneRow(task).transition(Settling.arriving)
                }
            }
        }
    }

    /// The part of a routine that's finished, as one card.
    private func doneRoutine(_ routine: Routines.Done.Routine) -> some View {
        let open = openDone.contains(routine.tod)
        let part = Routines.progress(routine.tasks) { store.status(of: $0, on: selectedDate) }
        let progress = Routines.Progress(total: routine.total, done: part.done, skipped: part.skipped, next: nil)
        return VStack(alignment: .leading, spacing: 10) {
            RoutineCard(tod: routine.tod, progress: progress, left: [], open: open, quiet: true,
                        line: routine.tasks.count == routine.total || part.skipped > 0 ? part.line : "\(part.done) of \(routine.total) done") {
                Haptics.selection()
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                    if open { openDone.remove(routine.tod) } else { openDone.insert(routine.tod) }
                }
            }
            if open {
                RoutineList {
                    ForEach(routine.tasks) { task in
                        doneRow(task).transition(Settling.arriving)
                    }
                }
            }
        }
    }

    private func doneRow(_ task: PlanTask) -> some View {
        card(task, upNext: false, quiet: true)
            .contextMenu { contextMenu(for: task) }
    }

    /// `section` is the list the row belongs to, in order, so a drop knows its neighbours.
    private func row(_ task: PlanTask, upNext: Bool, in section: [PlanTask]) -> some View {
        PlanRow(drag: drag, task: task, section: section, grouping: store.settings.groupRoutines, onDrop: drop) {
            card(task, upNext: upNext)
        }
        .contextMenu { contextMenu(for: task) }
        .accessibilityAction(named: "Move up") { nudge(task, in: section, by: -1) }
        .accessibilityAction(named: "Move down") { nudge(task, in: section, by: 1) }
    }

    private func gapDrop(_ anchor: String, _ tod: TimeOfDay, height: CGFloat, _ gap: @escaping (Bool) -> ([PlanTask], [PlanTask])) -> PlanGapDrop {
        PlanGapDrop(drag: drag, anchor: anchor, section: tod, gap: { let g = gap($0); return (before: g.0, after: g.1) }, height: height,
                    grouping: store.settings.groupRoutines, onDrop: drop)
    }

    /// Puts a task where it was dropped. A routine that would change its time asks first whether that's for good.
    private func drop(_ task: PlanTask, _ spot: Arrange.Spot) {
        guard let now = store.task(withId: task.id) else { return }
        if now.isRepeating && Arrange.changesTime(now, spot) {
            retime = Retime(task: now, spot: spot, date: selectedDate)
            return
        }
        Haptics.success()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.place(now, on: selectedDate, at: spot) }
    }

    private func nudge(_ task: PlanTask, in section: [PlanTask], by step: Int) {
        let others = section.filter { $0.id != task.id }
        guard let i = section.firstIndex(where: { $0.id == task.id }), i + step >= 0, i + step <= others.count else { return }
        drop(task, Arrange.spot(for: task, in: task.timeOfDay, before: Array(others.prefix(i + step)), after: Array(others.dropFirst(i + step)),
                                grouping: store.settings.groupRoutines))
    }

    private var retimeTitle: String {
        guard let r = retime else { return "" }
        return "Move \(r.task.title) to \(r.spot.startMinute.map { Day.timeString($0) } ?? r.spot.timeOfDay.label.lowercased())?"
    }

    private func finishRetime(onlyThis: Bool) {
        guard let r = retime else { return }
        retime = nil
        Haptics.success()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.place(r.task, on: r.date, at: r.spot, onlyThis: onlyThis) }
    }

    private func card(_ task: PlanTask, upNext: Bool, quiet: Bool = false) -> some View {
        TaskCard(emoji: task.emoji,
                 title: task.title,
                 meta: meta(for: task),
                 color: Color.task(task.color),
                 status: store.status(of: task, on: selectedDate),
                 upNext: upNext,
                 quiet: quiet,
                 points: points(for: task, quiet: quiet),
                 onTap: { detail = DetailContext(taskId: task.id, date: selectedDate) },
                 onCheck: { check(task) },
                 onSkip: {
                     Haptics.medium()
                     skip(task)
                 })
    }

    /// Nothing for what was skipped.
    private func points(for task: PlanTask, quiet: Bool) -> PointsLabel? {
        let status = store.status(of: task, on: selectedDate)
        return status == .skipped ? nil : PointsLabel(task.id, day: status == .done ? Day.key(selectedDate) : nil, in: store.game, quiet: quiet)
    }

    @ViewBuilder private func contextMenu(for task: PlanTask) -> some View {
        Button { check(task) } label: {
            Label(store.status(of: task, on: selectedDate) == .done ? "Mark not done" : "Mark done", systemImage: "checkmark.circle")
        }
        Button { skip(task) } label: {
            Label(store.status(of: task, on: selectedDate) == .skipped ? "Don't skip" : "Skip today", systemImage: "forward")
        }
        Button { onFocus(task, false) } label: { Label("Focus on this", systemImage: "timer") }
        Button { editor = EditorContext(task: task, isNew: false, date: selectedDate) } label: { Label("Edit", systemImage: "pencil") }
        Button { store.moveToTomorrow(task, from: selectedDate) } label: { Label("Move to tomorrow", systemImage: "arrow.turn.down.right") }
        Divider()
        if task.isRepeating {
            Button(role: .destructive) { store.delete(task, onlyOn: selectedDate) } label: { Label("Remove from this day", systemImage: "minus.circle") }
            Button(role: .destructive) { store.delete(task, onlyOn: nil) } label: { Label("Delete routine", systemImage: "trash") }
        } else {
            Button(role: .destructive) { store.delete(task, onlyOn: nil) } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private func skip(_ task: PlanTask) {
        withAnimation(Settling.motion) { store.toggleSkip(task, on: selectedDate) }
    }

    private func check(_ task: PlanTask, on date: Date? = nil) {
        // A task that's unticked goes straight back to its place.
        if withAnimation(Settling.motion, { store.toggleDone(task, on: date ?? selectedDate) }) {
            Haptics.success()
            confetti += 1
        } else {
            Haptics.light()
        }
    }

    private func meta(for task: PlanTask) -> String {
        var parts: [String] = []
        if let start = task.startMinute { parts.append(Day.timeString(start)) }
        parts.append(Day.duration(task.minutes))
        if !task.subtasks.isEmpty {
            let done = task.subtasks.filter { store.isSubtaskDone($0, of: task, on: selectedDate) }.count
            parts.append("\(done)/\(task.subtasks.count) steps")
        }
        if let tags = task.tags, !tags.isEmpty { parts.append(tags.map { "#\($0)" }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }

    private func runDemoHook(_ proxy: ScrollViewProxy) {
        guard Demo.isActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch Demo.name {
            case "day-scroll", "day-routine", "day-flat":
                proxy.scrollTo(TimeOfDay.morning, anchor: .top)
            case "day-done":
                openDone = [.morning]
                proxy.scrollTo("done", anchor: .top)
            case "detail":
                if let t = store.data.tasks.first(where: { !$0.subtasks.isEmpty }) {
                    detail = DetailContext(taskId: t.id, date: selectedDate)
                }
            case "editor":
                if let t = store.data.tasks.first(where: { $0.title == "Breakfast" }) ?? store.data.tasks.first {
                    editor = EditorContext(task: t, isNew: false, date: selectedDate)
                }
            case "detail-routine", "reschedule":
                if let t = store.data.tasks.first(where: { $0.title == "Breakfast" }) {
                    detail = DetailContext(taskId: t.id, date: selectedDate)
                }
            case "leftovers":
                reviewing = true
            case "detail-game", "part-game":
                if let t = store.data.tasks.last(where: { $0.title == "Write the results section" }) { detail = DetailContext(taskId: t.id, date: selectedDate) }
            case "quick-game":
                var draft = EntryDraft(day: selectedDate)
                draft.title = "Read a paper for my thesis"
                quickAdd = QuickAddContext(draft: draft)
            case "day-tags":
                tagFilter = "money"
            case "detail-tags":
                if let t = store.data.tasks.first(where: { $0.title == "Pay rent" }) { detail = DetailContext(taskId: t.id, date: selectedDate) }
            case "editor-tags":
                if let t = store.data.tasks.first(where: { $0.title == "Pay rent" }) { editor = EditorContext(task: t, isNew: false, date: selectedDate) }
            case "detail-gemini":
                if let t = store.data.tasks.first(where: { $0.title == "Pay rent" }) {
                    detail = DetailContext(taskId: t.id, date: selectedDate)
                }
            case "editor-gemini":
                var draft = EntryDraft(day: selectedDate)
                draft.title = "Call the dentist"
                editor = EditorContext(draft: draft)
            case "editor-new":
                editor = EditorContext(draft: EntryDraft(day: selectedDate, timeOfDay: .morning))
            case "quick-add":
                quickAdd = QuickAddContext(draft: EntryDraft(day: selectedDate, timeOfDay: .morning))
            case "mood":
                showMood = true
            case "settings", "settings-off", "cal-settings", "cal-reminders", "widgets", "settings-gemini", "settings-gemini-setup", "github-sync":
                nav.settings = .day
            default:
                break
            }
        }
    }
}

// MARK: - Week strip

/// A task in the day that can be picked up, and dropped above or below another one.
struct PlanRow<Card: View>: View {
    @ObservedObject var drag: PlanDrag
    let task: PlanTask
    let section: [PlanTask]
    let grouping: Bool
    let onDrop: (PlanTask, Arrange.Spot) -> Void
    @ViewBuilder let card: () -> Card

    @State private var height: CGFloat = 50

    var body: some View {
        card()
            .modifier(MeasuredHeight(height: $height))
            .gapLine(drag.gap, anchor: task.id.uuidString)
            .onDrag {
                drag.task = task
                drag.day = nil
                return NSItemProvider(object: task.title as NSString)
            }
            .onDrop(of: [.text], delegate: PlanGapDrop(drag: drag, anchor: task.id.uuidString, section: task.timeOfDay, gap: { lower in
                let i = (section.firstIndex { $0.id == task.id } ?? 0) + (lower ? 1 : 0)
                return (before: Array(section.prefix(i)), after: Array(section.dropFirst(i)))
            }, height: height, grouping: grouping, onDrop: onDrop))
    }
}

struct WeekStrip: View {
    @Binding var selected: Date
    @ObservedObject var drag: PlanDrag
    var onDrop: (PlanTask, Date) -> Void
    @State private var dragX: CGFloat = 0
    @Namespace private var selection

    var body: some View {
        let start = Day.startOfWeek(selected)
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                dayCell(Day.add(i, to: start))
            }
        }
        .offset(x: dragX * 0.3)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onChanged { value in
                    if abs(value.translation.width) > abs(value.translation.height) * 1.4 {
                        dragX = value.translation.width
                    }
                }
                .onEnded { value in
                    let horizontal = abs(value.translation.width) > abs(value.translation.height) * 1.4
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragX = 0 }
                    guard horizontal else { return }
                    if value.translation.width < -50 { shift(7) } else if value.translation.width > 50 { shift(-7) }
                }
        )
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = Day.same(day, selected)
        let isToday = Day.isToday(day)
        let hovering = drag.overDay == Day.key(day)
        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selected = day }
        } label: {
            VStack(spacing: 0) {
                Text(Day.weekdayLetter(day))
                    .font(.ui(9.5, .semibold))
                    .foregroundColor(isSelected ? Theme.text : Theme.secondaryText)
                    .padding(.top, 9)
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(AppFont.display(20))
                    .foregroundColor(isSelected ? Theme.text : Theme.secondaryText)
                    .padding(.top, 5)
                Capsule()
                    .fill(isToday ? (isSelected ? Theme.tertiaryText : Theme.accent) : Color.clear)
                    .frame(width: 28, height: 3)
                    .padding(.top, 7)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.soft)
                        .matchedGeometryEffect(id: "selected-day", in: selection)
                }
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(hovering ? Theme.chipSelected : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrop(of: [.text], delegate: PlanDayDrop(drag: drag, day: day, onDrop: onDrop))
    }

    private func shift(_ days: Int) {
        Haptics.selection()
        withAnimation(.easeInOut(duration: 0.25)) { selected = Day.add(days, to: selected) }
    }
}

// MARK: - Small pieces

struct ProgressCapsule: View {
    let fraction: Double
    var color: Color = Theme.accent
    var height: CGFloat = 6
    var track: Color = Theme.track

    @State private var shown = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(color)
                    .frame(width: max(height, geo.size.width * CGFloat(shown ? min(1, max(0, fraction)) : 0)))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: fraction)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.15)) { shown = true }
        }
    }
}

struct TipCard: View {
    let title: String
    let icon: String
    let color: Color
    var onTap: () -> Void
    var onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: icon)
                        .font(.system(size: 28, weight: .regular))
                        .foregroundColor(Color(hex: 0x111111))
                        .padding(.top, 4)
                    Spacer(minLength: 8)
                    Text(title)
                        .font(.ui(16))
                        .foregroundColor(Color(hex: 0x111111))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 22)
                .frame(width: 134, height: 134, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(color))
                // The palest card is almost the colour of the page in light mode.
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.black.opacity(0.07), lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.black.opacity(0.8))
                    .padding(13)
            }
            .accessibilityLabel("Dismiss")
        }
    }
}

struct DatePickerSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            DatePicker("", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding(.horizontal, 12)
                .padding(.top, 20)
            PrimaryButton(title: "Done") { dismiss() }
                .padding(.horizontal, 22)
            Spacer(minLength: 0)
        }
        .presentationDetents([.height(540), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
    }
}
