import SwiftUI
import UIKit
import UserNotifications

struct EditorContext: Identifiable {
    let id = UUID()
    var task: PlanTask
    var isNew: Bool
    var date: Date
}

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
    var onFocus: (PlanTask) -> Void
    var onGoToTab: (MainTab) -> Void

    @State private var collapsed: Set<TimeOfDay> = []
    @State private var editor: EditorContext?
    @State private var detail: DetailContext?
    @State private var showSettings = false
    @State private var showDatePicker = false
    @State private var showMood = false
    @State private var confetti = 0

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        titleRow.padding(.top, 22)
                        WeekStrip(selected: $selectedDate).padding(.top, 12)
                        progressRow.padding(.top, 12)
                        tips.padding(.top, 16)
                        sections.padding(.top, 22)
                        Color.clear.frame(height: 130)
                    }
                    .padding(.horizontal, 20)
                }
                .onAppear { runDemoHook(proxy) }
            }
            TopFade()
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .sheet(item: $detail) { ctx in
            TaskDetailSheet(taskId: ctx.taskId,
                            date: ctx.date,
                            onCelebrate: { confetti += 1 },
                            onFocus: onFocus)
                .environmentObject(store)
        }
        .sheet(item: $editor) { ctx in
            TaskEditor(task: ctx.task, isNew: ctx.isNew, date: ctx.date)
                .environmentObject(store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(cloud)
        }
        .sheet(isPresented: $showDatePicker) {
            DatePickerSheet(date: $selectedDate)
        }
        .sheet(isPresented: $showMood) {
            MoodSheet(date: Date(), existing: store.mood(on: Date()))
                .environmentObject(store)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            StreakBadges(streak: store.currentStreak, gems: store.gems)
            if cloud.isOn || cloud.isFailed {
                Button {
                    showSettings = true
                } label: {
                    SyncBadge(state: cloud.state)
                }
                .padding(.leading, 8)
            }
            Spacer()
            MenuPlusCapsule {
                Button { onPlanner() } label: { Label("Brain dump", systemImage: "sparkles") }
                Button { showMood = true } label: { Label("Daily reflection", systemImage: "face.smiling") }
                Button {
                    store.updateSettings { $0.showCompleted.toggle() }
                } label: {
                    Label(store.settings.showCompleted ? "Hide finished tasks" : "Show finished tasks",
                          systemImage: store.settings.showCompleted ? "eye.slash" : "eye")
                }
                if !Day.isToday(selectedDate) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { selectedDate = Date() }
                    } label: { Label("Go to today", systemImage: "arrow.uturn.backward") }
                }
                Divider()
                Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
            } onPlus: {
                editor = EditorContext(task: newTask(for: .anytime), isNew: true, date: selectedDate)
            }
        }
        .padding(.top, 6)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(weekdayTitle)
                .font(AppFont.display(46))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            Button {
                showDatePicker = true
            } label: {
                HStack(spacing: 6) {
                    Text(monthTitle)
                        .font(.system(size: 17, weight: .medium))
                        .tracking(1.2)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundColor(.white)
            }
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
                    ProgressCapsule(fraction: Double(p.done + p.skipped) / Double(max(1, p.total)))
                        .frame(maxWidth: 140)
                    Text(progressText(p.done, p.skipped, p.total))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                if !Day.isToday(selectedDate) {
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.25)) { selectedDate = Date() }
                    } label: {
                        Text("Today")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 30)
                            .background(Capsule().fill(Theme.elevated))
                    }
                }
            }
        }
    }

    private func progressText(_ done: Int, _ skipped: Int, _ total: Int) -> String {
        if done + skipped == total && total > 0 { return "All wrapped up ✨" }
        if skipped > 0 { return "\(done) of \(total) done · \(skipped) skipped" }
        return "\(done) of \(total) done"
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
                HStack(spacing: 14) {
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

    private var sections: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(TimeOfDay.allCases) { tod in
                section(tod).id(tod)
            }
        }
    }

    private func section(_ tod: TimeOfDay) -> some View {
        let all = store.tasks(on: selectedDate, in: tod)
        let visible = store.settings.showCompleted ? all : all.filter { store.status(of: $0, on: selectedDate) == nil }
        let isCollapsed = collapsed.contains(tod)
        let upNext = store.upNextTaskId(on: selectedDate)
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                Haptics.selection()
                withAnimation(.easeInOut(duration: 0.25)) {
                    if isCollapsed { collapsed.remove(tod) } else { collapsed.insert(tod) }
                }
            } label: {
                Pill(tod: tod, count: all.count, expanded: !isCollapsed, large: true)
            }
            .buttonStyle(PressableStyle())
            if !isCollapsed {
                ForEach(visible) { task in
                    row(task, upNext: upNext == task.id)
                }
                DashedSlot(placeholder: tod.placeholder) {
                    editor = EditorContext(task: newTask(for: tod), isNew: true, date: selectedDate)
                }
            }
        }
    }

    private func row(_ task: PlanTask, upNext: Bool) -> some View {
        TaskCard(emoji: task.emoji,
                 title: task.title,
                 meta: meta(for: task),
                 color: Pastel.of(task.color).color,
                 status: store.status(of: task, on: selectedDate),
                 upNext: upNext,
                 onTap: { detail = DetailContext(taskId: task.id, date: selectedDate) },
                 onCheck: { check(task) },
                 onSkip: {
                     Haptics.medium()
                     store.toggleSkip(task, on: selectedDate)
                 })
            .contextMenu { contextMenu(for: task) }
    }

    @ViewBuilder private func contextMenu(for task: PlanTask) -> some View {
        Button { check(task) } label: {
            Label(store.status(of: task, on: selectedDate) == .done ? "Mark not done" : "Mark done", systemImage: "checkmark.circle")
        }
        Button { store.toggleSkip(task, on: selectedDate) } label: { Label("Skip today", systemImage: "forward") }
        Button { onFocus(task) } label: { Label("Focus on this", systemImage: "timer") }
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

    private func check(_ task: PlanTask) {
        if store.toggleDone(task, on: selectedDate) {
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
        return parts.joined(separator: " · ")
    }

    private func runDemoHook(_ proxy: ScrollViewProxy) {
        guard Demo.isActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch Demo.name {
            case "day-scroll":
                proxy.scrollTo(TimeOfDay.morning, anchor: .top)
            case "detail":
                if let t = store.data.tasks.first(where: { !$0.subtasks.isEmpty }) {
                    detail = DetailContext(taskId: t.id, date: selectedDate)
                }
            case "editor":
                if let t = store.data.tasks.first(where: { $0.title == "Breakfast" }) ?? store.data.tasks.first {
                    editor = EditorContext(task: t, isNew: false, date: selectedDate)
                }
            case "mood":
                showMood = true
            case "settings":
                showSettings = true
            default:
                break
            }
        }
    }

    private func newTask(for tod: TimeOfDay) -> PlanTask {
        PlanTask(title: "",
                 emoji: "✨",
                 color: Pastel.allCases.randomElement()?.rawValue ?? 0,
                 minutes: 15,
                 timeOfDay: tod,
                 date: Day.key(selectedDate),
                 startDate: Day.key(selectedDate))
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    @Binding var selected: Date
    @State private var dragX: CGFloat = 0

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
        return Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.2)) { selected = day }
        } label: {
            VStack(spacing: 4) {
                Text(Day.weekdayLetter(day))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSelected ? .white : Theme.secondaryText)
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(AppFont.display(34))
                    .foregroundColor(isSelected ? .white : Color(hex: 0x8C8C91))
                Capsule()
                    .fill(isToday ? (isSelected ? Color(hex: 0x6B6B70) : Theme.accent) : Color.clear)
                    .frame(width: 30, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(isSelected ? Color(hex: 0x1A1A1C) : Color.clear))
        }
        .buttonStyle(.plain)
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

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x252528))
                Capsule()
                    .fill(color)
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, fraction)))))
            }
        }
        .frame(height: height)
        .animation(.easeInOut(duration: 0.4), value: fraction)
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
                        .font(.system(size: 32, weight: .regular))
                        .foregroundColor(.black)
                    Spacer(minLength: 8)
                    Text(title)
                        .font(.system(size: 19))
                        .foregroundColor(Color(hex: 0x111111))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .frame(width: 140, height: 140, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(color))
            }
            .buttonStyle(PressableStyle())
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black.opacity(0.8))
                    .padding(14)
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
