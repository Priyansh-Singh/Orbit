import SwiftUI
import UniformTypeIdentifiers

enum PlanMode: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The day this mode moves to when you swipe.
    func step(_ by: Int, from date: Date) -> Date {
        switch self {
        case .day: return Day.add(by, to: date)
        case .week: return Day.add(by * 7, to: date)
        case .month:
            // The first of the month, or today if it's in there.
            let cal = Calendar.current
            guard let there = cal.date(byAdding: .month, value: by, to: date) else { return date }
            if cal.isDate(there, equalTo: Date(), toGranularity: .month) { return Date() }
            return cal.date(from: cal.dateComponents([.year, .month], from: there)) ?? there
        }
    }
}

struct PlanModeSwitch: View {
    @Binding var mode: PlanMode
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PlanMode.allCases) { m in
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { mode = m }
                } label: {
                    Text(m.title)
                        .font(.ui(13, .semibold))
                        .foregroundColor(mode == m ? Theme.text : Theme.secondaryText)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .frame(height: 32)
                        .background {
                            if mode == m { Capsule().fill(Theme.chipSelected).matchedGeometryEffect(id: "mode", in: selection) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == m ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        .overlay(Capsule().stroke(Theme.cardBorder, lineWidth: 1))
    }
}

/// Swiping sideways goes to the next or the previous week or month, without getting in the way of scrolling.
struct SideSwipe: ViewModifier {
    var onSwipe: (Int) -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let (x, y) = (value.translation.width, value.translation.height)
                    guard abs(x) > 60, abs(x) > abs(y) * 1.8 else { return }
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.25)) { onSwipe(x < 0 ? 1 : -1) }
                }
        )
    }
}

/// What's on a day, with the routines set apart: they're the same most days.
struct DayDigest {
    struct Routine: Identifiable {
        let tod: TimeOfDay
        let progress: Routines.Progress
        var id: TimeOfDay { tod }
    }

    var entries: [PlanEntry] = []
    var routines: [Routine] = []

    /// Every tick on these days, for Settling.
    @MainActor static func ticks(_ days: [Date], store: AppStore) -> Set<String> {
        var out: Set<String> = []
        for key in days.map({ Day.key($0) }) {
            for id in (store.data.status[key] ?? [:]).keys { out.insert("\(key) \(id)") }
        }
        return out
    }

    /// Finished tasks come last, except the `held` ones that were ticked a moment ago.
    @MainActor init(_ day: Date, store: AppStore, tag: String?, held: Set<String> = []) {
        let events = tag == nil ? PhoneCalendars.shared.events(on: day) : []
        let key = Day.key(day)
        var finished: [PlanTask] = []
        for tod in TimeOfDay.allCases {
            var tasks = store.tasks(on: day, in: tod)
            if let tag = tag { tasks = tasks.filter { ($0.tags ?? []).contains { $0.lowercased() == tag.lowercased() } } }
            if store.settings.groupRoutines && tag == nil {
                let split = Routines.split(tasks)
                if !split.routine.isEmpty {
                    routines.append(Routine(tod: tod, progress: Routines.progress(split.routine) { store.status(of: $0, on: day) }))
                }
                tasks = split.rest
            }
            let gone = tasks.filter { store.status(of: $0, on: day) != nil && !held.contains("\(key) \($0.id.uuidString)") }
            if !gone.isEmpty {
                let over = Set(gone.map { $0.id })
                tasks = tasks.filter { !over.contains($0.id) }
                if store.settings.showCompleted { finished += gone }
            }
            entries += PlanEntry.mix(tasks, events.filter { $0.timeOfDay == tod })
        }
        entries += finished.map { .task($0) }
    }
}

/// What the week and the month need from the screen they're on.
struct PlanActions {
    var openDay: (Date) -> Void
    var openTask: (PlanTask, Date) -> Void
    var check: (PlanTask, Date) -> Void
    var move: (PlanTask, Date) -> Void
    /// A calendar event that became a task.
    var add: (PlanTask) -> Void
}

/// One line per task, for showing several days at once.
struct AgendaRow: View {
    let task: PlanTask
    let status: TaskStatus?
    var onTap: () -> Void
    var onCheck: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    EmojiBadge(emoji: task.emoji, color: Color.task(task.color), size: 26, muted: status != nil)
                    Text(task.title)
                        .font(.ui(14.5, .semibold))
                        .foregroundColor(status == nil ? Theme.text : Theme.tertiaryText)
                        .strikethrough(status != nil, color: Theme.tertiaryText)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(task.startMinute.map { Day.timeString($0) } ?? Day.duration(task.minutes))
                        .font(.ui(12))
                        .foregroundColor(Theme.secondaryText)
                }
                .frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: onCheck) {
                CheckCircle(status: status, size: 18)
                    .frame(width: 38, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(status == .done ? "Mark \(task.title) not done" : "Finish \(task.title)")
        }
        .padding(.leading, 2)
    }
}

/// The tasks and events of one day, in short.
struct AgendaList: View {
    @EnvironmentObject var store: AppStore
    let day: Date
    let digest: DayDigest
    let drag: PlanDrag
    let actions: PlanActions

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !digest.routines.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(digest.routines) { routine in chip(routine) }
                }
                .padding(.bottom, 2)
            }
            ForEach(digest.entries) { entry in
                switch entry {
                case .task(let task):
                    AgendaRow(task: task, status: store.status(of: task, on: day),
                              onTap: { actions.openTask(task, day) },
                              onCheck: { actions.check(task, day) })
                        .onDrag {
                            drag.task = task
                            drag.day = day
                            return NSItemProvider(object: task.title as NSString)
                        }
                case .event(let event):
                    EventCard(event: event, day: day, compact: true, onTask: actions.add)
                }
            }
            if digest.entries.isEmpty && digest.routines.isEmpty {
                Text("Nothing planned")
                    .font(.ui(13.5))
                    .foregroundColor(Theme.tertiaryText)
                    .padding(.vertical, 6)
            }
        }
    }

    private func chip(_ routine: DayDigest.Routine) -> some View {
        let p = routine.progress
        return Button { actions.openDay(day) } label: {
            HStack(spacing: 6) {
                Image(systemName: p.finished ? "checkmark" : routine.tod.icon).font(.system(size: 10.5, weight: .bold))
                Text("\(p.done + p.skipped)/\(p.total)")
                    .font(.ui(12, .medium))
            }
            .foregroundColor(p.finished ? Theme.tertiaryText : Theme.softText)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Theme.menuPill))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(Routines.title(routine.tod)), \(p.line)")
    }
}

/// Seven days under each other. Hold a task to drag it to another day.
struct WeekView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var settling = Settling()
    @ObservedObject var drag: PlanDrag
    @ObservedObject private var phone = PhoneCalendars.shared
    let date: Date
    let tag: String?
    let actions: PlanActions

    init(date: Date, tag: String?, drag: PlanDrag, actions: PlanActions) {
        self.date = date
        self.tag = tag
        self.drag = drag
        self.actions = actions
    }

    var body: some View {
        let start = Day.startOfWeek(date)
        let days = (0..<7).map { Day.add($0, to: start) }
        let held = settling.waiting(in: "\(Day.key(start)) \(tag ?? "")", DayDigest.ticks(days, store: store))
        VStack(spacing: 10) {
            ForEach(0..<7, id: \.self) { i in
                card(days[i], held: held)
            }
        }
    }

    private func card(_ day: Date, held: Set<String>) -> some View {
        let today = Day.isToday(day)
        let hovering = drag.overDay == Day.key(day)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Button { actions.openDay(day) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Calendar.current.component(.day, from: day))")
                        .font(AppFont.display(24))
                        .foregroundColor(today ? Theme.hint : Theme.text)
                    Text(Day.weekdayName(day))
                        .font(.ui(14, .semibold))
                        .foregroundColor(today ? Theme.hint : Theme.secondaryText)
                    if today {
                        Text("Today")
                            .font(.ui(11, .bold))
                            .foregroundColor(Theme.text)
                            .padding(.horizontal, 8)
                            .frame(height: 20)
                            .background(Capsule().fill(Theme.chipSelected))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.tertiaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the day")
            AgendaList(day: day, digest: DayDigest(day, store: store, tag: tag, held: held), drag: drag, actions: actions)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .background(shape.fill(hovering ? Theme.chipSelected : Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        .overlay(shape.stroke(hovering ? Theme.hint : today ? Theme.accent.opacity(0.7) : Theme.cardBorder, lineWidth: hovering || today ? 1.5 : 1))
        .onDrop(of: [.text], delegate: PlanDayDrop(drag: drag, day: day, onDrop: actions.move))
        .id(Day.key(day))
    }
}

/// The month as a grid, with the chosen day written out below it.
struct MonthView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var settling = Settling()
    @ObservedObject var drag: PlanDrag
    @ObservedObject private var phone = PhoneCalendars.shared
    @Binding var selected: Date
    let tag: String?
    let actions: PlanActions

    init(selected: Binding<Date>, tag: String?, drag: PlanDrag, actions: PlanActions) {
        _selected = selected
        self.tag = tag
        self.drag = drag
        self.actions = actions
    }

    /// Whole weeks, from the one with the first of the month to the one with the last.
    static func weeks(of date: Date, calendar: Calendar = .current) -> [[Date]] {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let first = Day.startOfWeek(month.start)
        var weeks: [[Date]] = []
        var day = first
        while day < month.end {
            weeks.append((0..<7).map { Day.add($0, to: day) })
            day = Day.add(7, to: day)
        }
        return weeks
    }

    var body: some View {
        let weeks = Self.weeks(of: selected)
        let held = settling.waiting(in: "\(Day.key(selected)) \(tag ?? "")", DayDigest.ticks([selected], store: store))
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(weeks.first ?? [], id: \.self) { day in
                        Text(Day.weekdayLetter(day))
                            .font(.ui(10.5, .semibold))
                            .foregroundColor(Theme.tertiaryText)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                ForEach(weeks, id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(week, id: \.self) { day in cell(day) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Button { actions.openDay(selected) } label: {
                    HStack {
                        Text(Day.fullTitle(selected))
                            .font(.ui(15.5, .semibold))
                            .foregroundColor(Theme.text)
                        Spacer()
                        Text("Open")
                            .font(.ui(13.5, .semibold))
                            .foregroundColor(Theme.hint)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                AgendaList(day: selected, digest: DayDigest(selected, store: store, tag: tag, held: held), drag: drag, actions: actions)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
    }

    private func cell(_ day: Date) -> some View {
        let inMonth = Calendar.current.isDate(day, equalTo: selected, toGranularity: .month)
        let isSelected = Day.same(day, selected)
        let today = Day.isToday(day)
        let hovering = drag.overDay == Day.key(day)
        let digest = DayDigest(day, store: store, tag: tag)
        let progress = store.dayProgress(on: day)
        let wrapped = progress.total > 0 && progress.done + progress.skipped == progress.total
        return Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.2)) { selected = day }
        } label: {
            VStack(spacing: 5) {
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(AppFont.display(18))
                    .foregroundColor(today ? .white : inMonth ? Theme.text : Theme.tertiaryText)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(today ? Color(hex: 0x6A53D8) : Color.clear))
                marks(digest, wrapped: wrapped)
                    .frame(height: 8)
                    .opacity(inMonth ? 1 : 0.45)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(hovering ? Theme.chipSelected : isSelected ? Theme.soft : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrop(of: [.text], delegate: PlanDayDrop(drag: drag, day: day, onDrop: actions.move))
        .accessibilityLabel("\(Day.fullTitle(day)), \(digest.entries.count) things\(wrapped ? ", all done" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A dot for each thing out of the ordinary: tasks as circles, events as bars. A tick when the day is all done.
    @ViewBuilder private func marks(_ digest: DayDigest, wrapped: Bool) -> some View {
        if wrapped {
            Image(systemName: "checkmark").font(.system(size: 8.5, weight: .heavy)).foregroundColor(Theme.hint)
        } else {
            HStack(spacing: 3) {
                ForEach(digest.entries.prefix(3)) { entry in
                    switch entry {
                    case .task(let task): Circle().fill(Color.task(task.color)).frame(width: 6, height: 6)
                    case .event(let event): Capsule().fill(Color(hex: UInt32(event.event.color))).frame(width: 11, height: 4)
                    }
                }
                if digest.entries.count > 3 {
                    Text("+").font(.ui(9, .bold)).foregroundColor(Theme.secondaryText)
                }
            }
        }
    }
}
