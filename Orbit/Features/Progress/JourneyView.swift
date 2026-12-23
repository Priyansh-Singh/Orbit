import SwiftUI

struct JourneyView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var cloud: SyncEngine

    @State private var selectedMilestone: Int?
    /// Goes up with every tap, to play the unlock again.
    @State private var plays = 0
    @State private var weekOffset = 0
    @State private var moodDate: Date?
    @ObservedObject private var nav = Navigator.shared
    @State private var editingName = false
    @State private var nameText = ""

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
            MilestoneBackground(tint: tint)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        milestoneCarousel
                            .padding(.top, 10)
                        statsCard
                            .padding(.horizontal, 16)
                            .padding(.top, 26)
                            .id("stats")
                        weekCard
                            .padding(.horizontal, 16)
                            .padding(.top, 28)
                        moodCard
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                        Color.clear.frame(height: NativeBar.room(130))
                    }
                }
                .pinnedHeader {
                    header.padding(.horizontal, 16)
                }
                .onAppear {
                    guard Demo.name == "progress-scroll" else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        proxy.scrollTo("stats", anchor: UnitPoint(x: 0.5, y: 0.02))
                    }
                }
            }
            TopFade(color: tint, header: 44).zIndex(1)
        }
        .modifier(SettingsDoor(tab: .progress))
        .sheet(item: Binding(get: { moodDate.map { MoodTarget(date: $0) } }, set: { moodDate = $0?.date })) { target in
            MoodSheet(date: target.date, existing: store.mood(on: target.date))
                .environmentObject(store)
        }
        .alert("Your name", isPresented: $editingName) {
            TextField("Name", text: $nameText)
            Button("Save") { store.setName(nameText) }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Header

    @available(iOS 26.0, *)
    @ToolbarContentBuilder private var buttons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: editName) {
                Text(name).font(.ui(16.5, .medium)).lineLimit(1).padding(.horizontal, 6)
            }
            .tint(Theme.text)
            .accessibilityHint("Changes your name")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") }
                .tint(Theme.text)
                .accessibilityLabel("Share")
            Button { nav.settings = .progress } label: { Image(systemName: "gearshape") }
                .tint(Theme.text)
                .accessibilityLabel("Settings")
        }
    }

    private var name: String { store.userName.isEmpty ? "You" : store.userName }

    private func editName() {
        nameText = store.userName
        editingName = true
    }

    private var header: some View {
        HStack {
            Button(action: editName) {
                Text(name)
                    .font(.ui(16.5, .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .padding(.horizontal, 24)
                    .frame(height: 44)
                    .contentShape(Capsule())
                    .liquidGlass(in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            HStack(spacing: 0) {
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .regular))
                        .frame(width: 50, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Share")
                Button {
                    nav.settings = .progress
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 19, weight: .regular))
                        .frame(width: 50, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Settings")
            }
            .foregroundColor(Theme.text)
            .liquidGlass(in: Capsule())
        }
        .frame(height: 44)
    }

    private var shareText: String {
        let streak = store.currentStreak
        return "I'm on a \(streak)-day streak in Orbit and have finished \(store.gems) tasks ✨"
    }

    // MARK: Milestones

    private var tint: Color {
        Milestone.reached(store.data.unlockedMilestones).map { StreakArt.glow($0.palette) } ?? Theme.silverTop
    }

    private var currentMilestoneDays: Int {
        if let s = selectedMilestone { return s }
        return (Milestone.reached(store.data.unlockedMilestones) ?? Milestone.all[0]).days
    }

    private var milestoneCarousel: some View {
        VStack(spacing: -1) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Milestone.all) { m in
                            Button {
                                Haptics.selection()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    selectedMilestone = m.days
                                    plays += 1
                                    proxy.scrollTo(m.days, anchor: .center)
                                }
                            } label: {
                                milestoneOrb(m, selected: m.days == currentMilestoneDays)
                            }
                            .buttonStyle(.plain)
                            .id(m.days)
                        }
                    }
                    .padding(.horizontal, 135)
                    .frame(height: 124)
                    // Room for the shadow under the icons, taken back below.
                    .padding(.bottom, 24)
                }
                .padding(.bottom, -24)
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo(currentMilestoneDays, anchor: .center) }
                }
            }
            milestoneCaption
        }
    }

    private func milestoneOrb(_ m: Milestone, selected: Bool) -> some View {
        // Only the ones that can be on screen move.
        let here = Milestone.all.firstIndex { $0.days == currentMilestoneDays } ?? 0
        let away = abs((Milestone.all.firstIndex(of: m) ?? 0) - here)
        return MilestoneIcon(icon: m.palette, size: selected ? 128 : 76, locked: !store.isUnlocked(m), moving: away <= 3, play: selected ? plays : 0)
            .frame(width: selected ? 120 : 71, height: 124)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("\(m.name), \(store.isUnlocked(m) ? "unlocked" : "locked")")
    }

    private var milestoneCaption: some View {
        let m = Milestone.all.first { $0.days == currentMilestoneDays } ?? Milestone.all[0]
        let unlocked = store.isUnlocked(m)
        return VStack(spacing: 3) {
            Text(m.name)
                .font(AppFont.serif(16))
                .foregroundColor(Theme.text)
            Text(unlocked ? "\(m.days) day\(m.days == 1 ? "" : "s") · unlocked" : "Reach a \(m.days)-day streak")
                .font(.ui(12.5, .medium))
                .tracking(1.2)
                .foregroundColor(Theme.text.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .id(m.days)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.25), value: m.days)
    }

    // MARK: Stats

    private var statsCard: some View {
        let streak = store.currentStreak
        let next = Milestone.next(after: streak)
        let target = next?.days ?? max(streak, 1)
        let done = store.gems
        let goal = Milestone.nextCompletionGoal(after: done)
        let cardColor = Theme.card
        return HStack(spacing: 0) {
            statColumn(icon: AnyView(LivingFlame(height: 44, aspect: 0.72, style: .deep, embers: true)),
                       iconLift: 18,
                       value: streak,
                       title: "DAY STREAK",
                       fraction: Double(streak) / Double(max(1, target)),
                       caption: next == nil ? "All milestones reached" : "\(streak)/\(target) days",
                       color: Theme.accent)
            Rectangle()
                .fill(Theme.menuPill)
                .frame(width: 1)
                .padding(.vertical, 14)
            statColumn(icon: AnyView(LivingOrb(size: 47, tone: .teal, twinkles: false, fade: cardColor)),
                       iconLift: 18,
                       value: done,
                       title: "COMPLETED",
                       fraction: Double(done) / Double(max(1, goal)),
                       caption: "\(done)/\(goal) task\(goal == 1 ? "" : "s")",
                       color: Color(hex: 0x4FB3AE))
        }
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cardColor).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
    }

    private func statColumn(icon: AnyView, iconLift: CGFloat, value: Int, title: String, fraction: Double, caption: String, color: Color) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                icon
                    .offset(y: -iconLift)
                Text("\(value)")
                    .font(AppFont.number(32))
                    .foregroundColor(Theme.text)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: value)
                    .shadow(color: Color(dark: 0x000000, light: 0xFFFFFF).opacity(0.55), radius: 5)
            }
            .frame(height: 62, alignment: .bottom)
            Text(title)
                .font(.ui(11.5, .medium))
                .tracking(0.6)
                .foregroundColor(Theme.text)
                .padding(.top, 4)
            ProgressCapsule(fraction: fraction, color: color, height: 6, track: Theme.menuPill)
                .frame(width: 90)
                .padding(.top, 20)
            Text(caption)
                .font(.ui(13, .medium))
                .tracking(1.2)
                .foregroundColor(Theme.text.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 45)
        .padding(.bottom, 17)
    }

    // MARK: Week

    private var weekStart: Date {
        Day.add(weekOffset * 7, to: Day.startOfWeek(Date()))
    }

    private var weekCard: some View {
        let days = (0..<7).map { Day.add($0, to: weekStart) }
        let counts = days.map { store.completedCount(on: $0) }
        let maxCount = max(1, counts.max() ?? 1)
        let focusTotal = days.reduce(0) { $0 + store.focusMinutes(on: $1) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your week")
                    .font(AppFont.display(21))
                    .foregroundColor(Theme.text)
                Spacer()
                Text("\(counts.reduce(0, +)) done · \(Day.duration(focusTotal)) focus")
                    .font(.ui(12.5, .medium))
                    .foregroundColor(Theme.secondaryText)
            }
            HStack(alignment: .bottom, spacing: 9) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 6) {
                        Text(counts[i] > 0 ? "\(counts[i])" : "")
                            .font(.ui(11, .semibold))
                            .foregroundColor(Theme.secondaryText)
                        WeekBar(height: max(6, CGFloat(counts[i]) / CGFloat(maxCount) * 70),
                                color: Day.isToday(days[i]) ? Theme.accent : Color(dark: 0x4A4366, light: 0xD5CCFB),
                                delay: Double(i) * 0.05)
                        Text(Day.weekdayLetter(days[i]))
                            .font(.ui(11.5, .semibold))
                            .foregroundColor(Day.isToday(days[i]) ? Theme.text : Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 108, alignment: .bottom)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
    }

    // MARK: Mood

    private var moodCard: some View {
        let days = (0..<7).map { Day.add($0, to: weekStart) }
        return VStack(alignment: .leading, spacing: 18) {
            Text("Mood and Daily Reflection")
                .font(AppFont.display(21))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    moodDay(days[i])
                        .frame(maxWidth: .infinity)
                }
            }
            HStack {
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.2)) { weekOffset -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                }
                Spacer()
                Text(weekTitle)
                    .font(.ui(14.5, .semibold))
                Spacer()
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.2)) { weekOffset += 1 }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                }
                .disabled(weekOffset >= 0)
                .opacity(weekOffset >= 0 ? 0.3 : 1)
            }
            .foregroundColor(Theme.text)
            .padding(.horizontal, 6)
            .background(Capsule().stroke(Theme.menuPill, lineWidth: 1))
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
    }

    private var weekTitle: String {
        switch weekOffset {
        case 0: return "This week"
        case -1: return "Last week"
        default:
            let f = DateFormatter()
            f.dateFormat = "MMM d"
            return "Week of \(f.string(from: weekStart))"
        }
    }

    private func moodDay(_ day: Date) -> some View {
        let entry = store.mood(on: day)
        let isFuture = Day.start(day) > Day.start(Date())
        let isToday = Day.isToday(day)
        return VStack(spacing: 8) {
            Button {
                Haptics.light()
                moodDate = day
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.menuPill)
                        .frame(width: 34, height: 34)
                    if let entry = entry {
                        Text(Mood.emoji(entry.mood)).font(.system(size: 18))
                    } else if isToday {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.text.opacity(0.85))
                    }
                }
                .overlay(Circle().stroke(isToday ? Theme.accent.opacity(0.7) : Color.clear, lineWidth: 1.5))
            }
            .buttonStyle(PressableStyle())
            .disabled(isFuture)
            Text(Day.weekdayLetter(day))
                .font(.ui(11.5, .medium))
                .foregroundColor(isToday ? Theme.text : Theme.secondaryText)
        }
    }
}

/// A bar in the week chart that grows up from zero when it appears.
struct WeekBar: View {
    let height: CGFloat
    let color: Color
    var delay: Double = 0

    @State private var grown = false

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(color)
            .frame(height: grown ? height : 4)
            .animation(.spring(response: 0.6, dampingFraction: 0.75), value: height)
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.72).delay(0.2 + delay)) { grown = true }
            }
    }
}

struct MoodTarget: Identifiable {
    let date: Date
    var id: String { Day.key(date) }
}

// MARK: - Mood sheet

struct MoodSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let date: Date
    @State private var mood: Int
    @State private var wentWell: String
    @State private var tomorrow: String

    init(date: Date, existing: MoodEntry?) {
        self.date = date
        _mood = State(initialValue: existing?.mood ?? -1)
        _wentWell = State(initialValue: existing?.wentWell ?? "")
        _tomorrow = State(initialValue: existing?.tomorrow ?? "")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Day.isToday(date) ? "How are you, really?" : "How was that day?")
                        .font(AppFont.display(28))
                        .foregroundColor(Theme.text)
                    Text("No right answers. Noticing is the win.")
                        .font(.ui(15.5))
                        .foregroundColor(Theme.secondaryText)
                }
                .padding(.top, 30)
                HStack(spacing: 8) {
                    ForEach(0..<Mood.emojis.count, id: \.self) { i in
                        Button {
                            Haptics.selection()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { mood = i }
                        } label: {
                            VStack(spacing: 6) {
                                Text(Mood.emojis[i])
                                    .font(.system(size: 26))
                                    .scaleEffect(mood == i ? 1.15 : 1)
                                Text(Mood.labels[i])
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(mood == i ? Theme.text : Theme.secondaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mood == i ? Theme.chipSelected : Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(mood == i ? Theme.hint : Theme.cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                reflectionField(title: "One thing that went okay", text: $wentWell, prompt: "Even tiny things count")
                reflectionField(title: "One thing for tomorrow", text: $tomorrow, prompt: "Keep it small")
                PrimaryButton(title: "Save", enabled: mood >= 0) {
                    store.setMood(MoodEntry(mood: mood, wentWell: wentWell, tomorrow: tomorrow), on: date)
                    Haptics.success()
                    dismiss()
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
    }

    private func reflectionField(title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: title)
            TextField("", text: text, prompt: Text(prompt).foregroundColor(Theme.tertiaryText), axis: .vertical)
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
                .lineLimit(2...5)
                .padding(13)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
        }
    }
}
