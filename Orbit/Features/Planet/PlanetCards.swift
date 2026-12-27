import SwiftUI

// The cards of the Planet tab, and the check-in, which is on the day too.

// MARK: - Today

/// Today's points and how far they are from a good day, with a way to ask for less or for more.
struct TodayPanel: View {
    @EnvironmentObject var store: AppStore
    let game: GameView
    var onOpen: (PlanTask, Date) -> Void

    private var today: GameView.Today { game.today }
    private var day: String { game.today.score.day }

    var body: some View {
        Panel {
            HStack(spacing: 16) {
                GoalRing(fraction: today.score.big ? 1 : Double(today.score.points) / Double(max(1, today.score.bar)), size: 72, width: 6) {
                    VStack(spacing: 0) {
                        Text("\(today.score.points)")
                            .font(AppFont.display(24))
                            .foregroundColor(Theme.text)
                            .contentTransition(.numericText())
                        Text("of \(today.score.bar)")
                            .font(.ui(11))
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(today.score.points) of \(today.score.bar) points")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today")
                        .font(AppFont.display(21))
                        .foregroundColor(Theme.text)
                    PanelText(GoalText.line(for: today))
                    if !today.why.isEmpty && !today.score.isGood {
                        Text(today.why)
                            .font(.ui(13))
                            .foregroundColor(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            buttons
            if today.cut && !today.score.isGood { startHere }
            if today.more { dare }
            if game.days.count > 1 {
                WeekBars(days: Array(game.days.suffix(7)), today: day).padding(.top, 2)
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        if !today.score.resting {
            HStack(spacing: 9) {
                if !today.score.isGood {
                    PanelButton(title: today.cut ? "Made smaller" : "Too much today", enabled: !today.cut) { play(.cut(day: day)) }
                }
                if !(today.score.isGood && today.more) {
                    PanelButton(title: "Give me more", enabled: !today.more) { play(.more(day: day)) }
                }
            }
        }
    }

    private func play(_ action: GameAction) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { store.play(action) }
    }

    /// What's still open today, by what it's worth.
    private var open: [PlanTask] {
        store.tasks(on: Date()).filter { store.status(of: $0, on: Date()) == nil }.sorted { points($0) < points($1) }
    }
    private func points(_ task: PlanTask) -> Int { (game.price(of: task.id)?.p ?? 5) * 1000 + min(999, task.minutes) }

    @ViewBuilder private var startHere: some View {
        let named = today.small?.task.flatMap { UUID(uuidString: $0) }.flatMap { store.task(withId: $0) }
        let task = named ?? open.first
        if let say = today.small?.say ?? task?.title {
            note("Just start here", say) {
                if let task = task { PanelButton(title: "Open", strong: true, wide: false) { onOpen(task, Date()) } }
            }
        }
    }

    private var dare: some View {
        let done = today.challenge?.done ?? (store.data.game["earn/\(day)|challenge"] != nil)
        let say = today.challenge?.say ?? open.last.map { "Finish “\($0.title)” too" } ?? "Add one more thing you'd be glad to have done"
        return note("Challenge · \(today.challenge?.p ?? 3) extra points", say) {
            PanelButton(title: done ? "Done ✨" : "I did it", strong: !done, wide: false) { play(.challenge(day: day, done: !done)) }
        }
    }

    private func note<Button: View>(_ title: String, _ text: String, @ViewBuilder button: () -> Button) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.ui(13, .semibold))
                    .foregroundColor(Theme.secondaryText)
                Text(text)
                    .font(.ui(15.5, .medium))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            button()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.chipSelected.opacity(0.55)))
    }
}

// MARK: - Check-in

/// Last night's card from Claude. On the day it goes away once it's read; on the Planet tab it stays.
struct CheckInCard: View {
    @EnvironmentObject var store: AppStore
    let note: GameView.CheckIn
    var onDay = false

    var body: some View {
        Panel(tinted: true, spacing: 10) {
            PanelHead(title: "Check-in", value: note.day == Day.key(Date()) ? "Tonight" : note.kind == "plain" ? "" : "Last night")
            Text(note.text)
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(note.ideas) { idea in row(idea) }
            if onDay {
                LinkButton(title: "Got it") {
                    withAnimation(.easeInOut(duration: 0.25)) { store.play(.seen(["note/\(note.day)"])) }
                }
                .padding(.bottom, -8)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func row(_ idea: GameView.Idea) -> some View {
        HStack(spacing: 10) {
            Text(idea.say)
                .font(.ui(15, .medium))
                .foregroundColor(idea.state == nil ? Theme.text : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let state = idea.state {
                Text(state == "taken" ? "Done ✓" : "Skipped")
                    .font(.ui(13))
                    .foregroundColor(Theme.secondaryText)
            } else {
                Button {
                    Haptics.light()
                    withAnimation(.easeInOut(duration: 0.2)) { store.play(.idea(day: note.day, id: idea.id, taken: false)) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.secondaryText)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip: \(idea.say)")
                Button {
                    Haptics.success()
                    Navigator.shared.say(store.take(idea, from: note.day))
                } label: {
                    Text("Do it")
                        .font(.ui(14, .semibold))
                        .foregroundColor(Theme.onInverse)
                        .padding(.horizontal, 15)
                        .frame(height: 38)
                        .background(Capsule().fill(Theme.inverse))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Do it: \(idea.say)")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .frame(minHeight: 50)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.card.opacity(0.75)))
    }
}

// MARK: - How far a goal is

/// How far a goal is, what's left at your real speed, and who says so.
struct HowFar: View {
    @EnvironmentObject var store: AppStore
    let goal: GameGoal
    /// Your own number, while you're setting it.
    @State private var own: Double?

    private var isCounted: Bool { goal.measure != "finish" }
    private var today: String { Day.key(Date()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHead(title: goal.isDone ? "Finished" : "How far you are", value: amount)
            GoalBar(fraction: (own ?? goal.progress) / 100, height: 9)
            if goal.isOn {
                if !line.isEmpty { PanelText(line) }
                if goal.late, let due = goal.due {
                    PanelText("That's after \(GoalText.day(due)). One more day a week, a smaller goal or a later date would all work.")
                }
                if let judged = goal.judged, !judged.why.isEmpty {
                    Text("“\(judged.why)” \(GoalText.who(judged.by)), \(judged.day == today ? "today" : GoalText.day(judged.day))")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                controls
            }
        }
    }

    private var amount: String {
        guard isCounted else { return "\(Int((own ?? goal.progress).rounded()))%" }
        return "\(goal.count ?? 0) of \(goal.target ?? 0)\(goal.unit.map { " \($0)" } ?? "")"
    }

    private var line: String {
        var parts: [String] = []
        if let left = goal.left {
            parts.append("About \(GoalText.number(left)) \(left == 1 ? "hour" : "hours") left at your real speed.")
        } else if goal.hours > 0 {
            parts.append("\(GoalText.number(goal.hours)) hours put in so far.")
        } else if !isCounted && goal.judged == nil {
            parts.append("Nobody has judged it yet. Claude does at 11 PM, or you can.")
        }
        if let from = goal.from, let to = goal.to {
            parts.append("Done between \(GoalText.day(from)) and \(GoalText.day(to)).")
        } else if let due = goal.due {
            parts.append("You want it done by \(GoalText.day(due)).")
        }
        return parts.joined(separator: " ")
    }

    @ViewBuilder private var controls: some View {
        if goal.measure == "count" {
            HStack(spacing: 9) {
                PanelButton(title: "One more", strong: true) { store.play(.tally(goal: goal.id, day: today)) }
                if (goal.count ?? 0) > 0 { PanelButton(title: "One less") { store.play(.untally(goal: goal.id)) } }
            }
        } else if !isCounted {
            if let value = own {
                Slider(value: Binding(get: { value }, set: { own = $0 }), in: 0...100, step: 1)
                    .tint(Theme.accent)
                    .accessibilityLabel("How far it is, in percent")
                HStack(spacing: 9) {
                    PanelButton(title: "Save", strong: true) {
                        store.play(.far(goal: goal.id, done: Int(value.rounded()), day: today))
                        withAnimation(.easeInOut(duration: 0.2)) { own = nil }
                    }
                    PanelButton(title: "Cancel") { withAnimation(.easeInOut(duration: 0.2)) { own = nil } }
                }
            } else {
                LinkButton(title: "That's not right") { withAnimation(.easeInOut(duration: 0.2)) { own = goal.progress } }
                    .padding(.vertical, -6)
            }
        }
    }
}

// MARK: - Goals in rows

/// A big step or another goal: its name, when it's due and how full it is.
struct GoalRow: View {
    let goal: GameGoal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(goal.title)
                        .font(.ui(16, .semibold))
                        .foregroundColor(goal.isOn ? Theme.text : Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(GoalText.when(goal))
                        .font(.ui(14))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
                GoalBar(fraction: goal.isDone ? 1 : goal.progress / 100)
                    .opacity(goal.isAsleep ? 0.45 : 1)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.title), \(Int(goal.progress)) percent, \(GoalText.when(goal))")
        .accessibilityAddTraits(.isButton)
    }
}

/// One of this week's small goals, as a card like a task's.
struct CometRow: View {
    let goal: GameGoal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                EmojiBadge(emoji: goal.emoji, color: Pastel.allCases[goal.title.count % Pastel.allCases.count].color, size: 40, muted: !goal.isOn)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(.ui(16, .semibold))
                        .foregroundColor(goal.isOn ? Theme.text : Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text(goal.state == "flown" ? "The week is over. That's fine." : "\(goal.count ?? 0) of \(goal.target ?? 0)")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer(minLength: 6)
                GoalRing(fraction: goal.progress / 100, size: 28, width: 4) {
                    if goal.isDone { Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.accent) }
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
            .background(QuietCard(quiet: false, radius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }
}

/// A line to type one more small thing for a goal, for today.
struct SmallStepField: View {
    @EnvironmentObject var store: AppStore
    let goal: String
    @State private var text = ""

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.hint)
            TextField("", text: $text, prompt: Text("One small step, for today").foregroundColor(Theme.tertiaryText))
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
                .submitLabel(.done)
                .onSubmit {
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    Haptics.success()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.addSimple(text, goal: goal) }
                    text = ""
                    Navigator.shared.say("Added to today")
                }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.2, dash: [6, 5])))
    }
}

/// What's planned next for a goal, and a line to add one more small thing.
struct NextPanel: View {
    @EnvironmentObject var store: AppStore
    let planet: GamePlanet
    let game: GameView
    var onOpen: (PlanTask, Date) -> Void

    private struct Next: Identifiable {
        let task: PlanTask
        let day: Date
        var id: UUID { task.id }
    }

    /// Its own tasks and those of its big steps, the next day each of them is on.
    private var next: [Next] {
        let ids = Set(planet.goal.tasks + planet.moons.flatMap { id in game.moons.first { $0.id == id }?.tasks ?? [] })
        let today = Day.start(Date())
        let found: [Next] = store.data.tasks.filter { ids.contains($0.id.uuidString) }.compactMap { task in
            guard let day = store.nextDay(of: task, from: today) else { return nil }
            return Next(task: task, day: day)
        }
        return Array(found.sorted { $0.day < $1.day }.prefix(4))
    }

    var body: some View {
        let list = next
        Panel {
            PanelHead(title: "Next for this goal")
            if list.isEmpty { PanelText("Nothing planned for it yet. What's one small thing you could do?") }
            ForEach(list) { item in row(item.task, item.day) }
            SmallStepField(goal: planet.id)
        }
    }

    private func row(_ task: PlanTask, _ day: Date) -> some View {
        HStack(spacing: 11) {
            Button { onOpen(task, day) } label: {
                HStack(spacing: 11) {
                    EmojiBadge(emoji: task.emoji, color: Color.task(task.color), size: 34)
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(task.title)
                            .font(.ui(15.5, .semibold))
                            .foregroundColor(Theme.text)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Text("\(Day.shortTitle(day)) · \(Day.duration(task.minutes))")
                            .font(.ui(13))
                            .foregroundColor(Theme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                if withAnimation(Settling.motion, { store.toggleDone(task, on: day) }) { Haptics.success() }
            } label: {
                CheckCircle(status: nil)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Finish \(task.title)")
            .padding(.trailing, -10)
        }
    }
}

/// Everything probes brought to this planet. Tapping one flies to it.
struct FindsPanel: View {
    let planet: GamePlanet
    var onLook: (GameFind) -> Void

    var body: some View {
        Panel {
            PanelHead(title: "What your probes found", value: planet.finds.isEmpty ? "" : "\(planet.finds.count)")
            if planet.finds.isEmpty { PanelText("Nothing yet. Every five good days send a probe, and each one brings something that stays.") }
            ForEach(planet.finds.reversed().prefix(12), id: \.k) { find in row(find) }
        }
    }

    private func row(_ find: GameFind) -> some View {
        let name = GameRules.shared.finds[find.k]
        let asleep = planet.secret && name?.isSky != true
        return Button { onLook(find) } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(asleep ? Theme.menuPill : Theme.chipSelected)
                    if asleep {
                        Text("z").font(AppFont.display(17)).foregroundColor(Theme.tertiaryText)
                    } else {
                        PlanetPicture(planet: planet, size: 44, find: find)
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(asleep ? "Something is asleep here" : find.title)
                        .font(.ui(16, .semibold))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.leading)
                    Text((find.from.map { "The week of “\($0)”, " } ?? "Found ") + GoalText.day(find.day))
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                if find.n > 1 && !asleep {
                    Text("size \(find.n) of 3").font(.ui(13)).foregroundColor(Theme.secondaryText)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

extension GameFind {
    var title: String {
        guard let name = GameRules.shared.finds[k], name.sizes.indices.contains(n - 1) else { return "Something new" }
        return name.sizes[n - 1]
    }
}
