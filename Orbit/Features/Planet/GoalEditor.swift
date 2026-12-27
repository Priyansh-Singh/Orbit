import SwiftUI

/// A goal: what it is, how long it takes, and how you'll know it's done. Long ones become planets, medium ones moons,
/// short ones comets (docs/game.md).
struct GoalEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gemini = Gemini.shared

    let request: GoalRequest

    private struct Step: Identifiable {
        let id = UUID()
        var title: String
        var share: Int
    }

    @State private var title: String
    @State private var emoji: String
    @State private var picking = false
    @State private var kind: String
    @State private var measure: String
    @State private var target: Int
    @State private var unit: String
    @State private var per: Int
    @State private var due: String?
    @State private var dueOpen = false
    @State private var parent: String?
    @State private var share: Int
    @State private var steps: [Step] = []
    @State private var first = ""
    @State private var work: Task<Void, Never>?
    @State private var problem: String?
    @State private var sure = false
    /// A kind and a planet are only filled in for you once.
    @State private var ready = false
    @FocusState private var titleFocused: Bool

    init(request: GoalRequest) {
        self.request = request
        let goal = request.goal
        _title = State(initialValue: goal?.title ?? "")
        _emoji = State(initialValue: goal?.emoji ?? "")
        _kind = State(initialValue: goal?.kind ?? request.kind ?? "")
        _measure = State(initialValue: goal?.measure ?? "finish")
        _target = State(initialValue: goal?.target ?? 0)
        _unit = State(initialValue: goal?.measure == "count" ? goal?.unit ?? "" : "")
        _per = State(initialValue: goal?.per ?? 3)
        _due = State(initialValue: goal?.due)
        _parent = State(initialValue: goal == nil ? request.of : goal?.of)
        _share = State(initialValue: Int(goal?.share ?? 0))
    }

    private var goal: GameGoal? { request.goal }
    private var today: String { Day.key(Date()) }
    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var shown: String { emoji.isEmpty ? EmojiGuesser.emoji(for: title, fallback: kind == "comet" ? "☄️" : "🎯") : emoji }
    private var planets: [GamePlanet] { store.game?.planets.filter { $0.goal.isOn } ?? [] }
    private var weekStart: String { Day.key(Day.startOfWeek(Date())) }

    // MARK: How many fit at once (LIMITS in rules.ts)

    private var isFull: Bool {
        guard goal == nil, let game = store.game else { return false }
        switch kind {
        case "planet": return planets.count >= 2
        case "moon":
            let on = game.moons.filter { $0.isOn }
            return parent == nil ? on.filter { $0.of == nil }.count >= 3 : on.filter { $0.of == parent }.count >= 8
        default: return game.comets.filter { $0.made >= weekStart && $0.state != "flown" }.count >= 3
        }
    }

    private var fullText: String {
        switch kind {
        case "planet": return "Two planets at a time is enough. Finish one or put one to sleep first."
        case "moon": return parent == nil ? "Three moons at a time is enough. Finish one first." : "That's enough big steps for one goal. Finish one first."
        default: return "Three comets a week is enough."
        }
    }

    /// What's left of the planet for one more big step.
    private var freeShare: Int {
        let taken = store.game?.moons.filter { $0.of == parent && $0.id != goal?.id && !$0.isAsleep }.reduce(0) { $0 + ($1.share ?? 0) } ?? 0
        return max(5, 100 - Int(taken))
    }

    // MARK: The page

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: goal == nil ? "New goal" : "Edit goal", canSave: !cleanTitle.isEmpty && !isFull, onClose: { dismiss() }, onSave: save)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    titleCard
                    if goal == nil { kindCard }
                    if kind == "comet" {
                        timesCard
                    } else {
                        measureCard
                        dueCard
                    }
                    if kind == "moon" && !planets.isEmpty { parentCard }
                    if kind == "planet" && goal == nil && measure == "finish" { stepsCard }
                    if let goal = goal { endings(goal) }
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
        .onAppear(perform: prepare)
        .onDisappear { work?.cancel() }
        .confirmationDialog("Delete this goal?", isPresented: $sure, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let goal = goal { store.play(.forget(goal: goal.id)) }
                dismiss()
            }
        } message: {
            Text("Nothing has been done for it yet, so nothing is lost.")
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        if kind.isEmpty { kind = planets.isEmpty ? "planet" : "moon" }
        if goal == nil && parent == nil { parent = planets.first?.id }
        if Demo.name == "planet-goal" {
            title = "Get into a good master's"
            steps = [Step(title: "Pick five programmes", share: 10), Step(title: "Take the language test", share: 25), Step(title: "Write the statement", share: 35), Step(title: "Get two references", share: 15), Step(title: "Send the applications", share: 15)]
            first = "Open one programme's page"
        } else if goal == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true }
        }
    }

    private var titleCard: some View {
        MenuCard {
            HStack(spacing: 12) {
                TextField("", text: $title, prompt: Text("What do you want to get done?").foregroundColor(Theme.tertiaryText), axis: .vertical)
                    .font(AppFont.display(21))
                    .foregroundColor(Theme.text)
                    .lineLimit(1...3)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onChange(of: title) { value in
                        // Return means done here, not a new line.
                        guard value.contains("\n") else { return }
                        title = value.replacingOccurrences(of: "\n", with: "")
                        titleFocused = false
                    }
                Button {
                    Haptics.selection()
                    titleFocused = false
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) { picking.toggle() }
                } label: {
                    EmojiBadge(emoji: shown, color: Theme.chipSelected, size: 44)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Emoji")
            }
            .padding(.leading, 20)
            .padding(.trailing, 17)
            .padding(.vertical, 12)
            .frame(minHeight: 68)
            if picking {
                EmojiPicker(value: shown) { picked in
                    emoji = picked
                    withAnimation(.easeInOut(duration: 0.2)) { picking = false }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
    }

    private func head(_ text: String, _ side: String = "") -> some View {
        HStack {
            Text(text).font(.ui(16.5, .medium)).foregroundColor(Theme.text)
            Spacer()
            Text(side).font(.ui(14)).foregroundColor(Theme.secondaryText)
        }
    }

    private var kindCard: some View {
        MenuCard(padding: 17) {
            head("How long will it take?")
            HStack(spacing: 8) {
                kindButton("comet", "This week", "A comet")
                kindButton("moon", "A few weeks", "A moon")
                kindButton("planet", "Months", "A planet")
            }
            .padding(.top, 12)
            Text(isFull ? fullText : kind == "planet" ? "It grows as the goal gets done." : kind == "moon" ? "It fills up, and helps its planet grow." : "Worth half a good day extra when it's done.")
                .font(.ui(13.5))
                .foregroundColor(isFull ? Theme.danger : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 11)
        }
    }

    private func kindButton(_ value: String, _ label: String, _ sky: String) -> some View {
        let on = kind == value
        return Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.2)) { kind = value }
        } label: {
            VStack(spacing: 2) {
                Text(label).font(.ui(14.5, .semibold)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
                Text(sky).font(.ui(12.5)).foregroundColor(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(on ? Theme.chipSelected : Theme.menuPill.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(on ? Theme.hint : Color.clear, lineWidth: 1.4))
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var timesCard: some View {
        MenuCard(padding: 17) {
            amount("How many times this week?", value: Binding(get: { target > 0 ? target : 3 }, set: { target = $0 }), in: 1...14)
            Text("Tasks you link to it count by themselves.")
                .font(.ui(13.5))
                .foregroundColor(Theme.secondaryText)
                .padding(.top, 8)
        }
    }

    private func amount(_ label: String, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack(spacing: 8) {
                Text(label).font(.ui(15.5)).foregroundColor(Theme.text)
                Spacer(minLength: 0)
                Text("\(value.wrappedValue)").font(.ui(16, .semibold)).foregroundColor(Theme.text).monospacedDigit()
            }
        }
    }

    private var measureCard: some View {
        MenuCard(padding: 17) {
            head("How will you know it's done?")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                measureButton("finish", "It gets finished")
                measureButton("count", "I count it")
                measureButton("habit", "I keep it up")
            }
            .padding(.top, 12)
            if measure == "count" {
                VStack(spacing: 10) {
                    amount("Up to", value: Binding(get: { target > 0 ? target : 12 }, set: { target = $0 }), in: 1...9999)
                    TextField("", text: $unit, prompt: Text("What do you count? Books, pages, runs").foregroundColor(Theme.tertiaryText))
                        .font(.ui(15.5))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.menuPill.opacity(0.6)))
                }
                .padding(.top, 14)
            }
            if measure == "habit" {
                VStack(spacing: 10) {
                    amount("Good weeks", value: Binding(get: { target > 0 ? target : 8 }, set: { target = $0 }), in: 1...104)
                    amount("Days in each", value: $per, in: 1...7)
                }
                .padding(.top, 14)
            }
        }
    }

    private func measureButton(_ value: String, _ label: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.2)) { measure = value }
        } label: {
            SelectCapsule(title: label, selected: measure == value)
        }
        .buttonStyle(PressableStyle())
    }

    private var dueCard: some View {
        MenuCard {
            MenuRow(title: "By when?", icon: "calendar", value: due.map { GoalText.day($0) } ?? "No date", open: dueOpen) {
                titleFocused = false
                dueOpen.toggle()
                if dueOpen && due == nil { due = Day.key(Day.add(kind == "planet" ? 120 : 30, to: Date())) }
            } choices: {
                VStack(alignment: .leading, spacing: 4) {
                    DatePicker("By when", selection: dueDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(Theme.accent)
                    LinkButton(title: "No date") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            due = nil
                            dueOpen = false
                        }
                    }
                }
            }
        }
    }

    private var dueDate: Binding<Date> {
        Binding(get: { due.flatMap { Day.date(fromKey: $0) } ?? Date() }, set: { due = Day.key($0) })
    }

    private var parentCard: some View {
        MenuCard(padding: 17) {
            head("Part of")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(planets) { planet in
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.2)) { parent = planet.id }
                    } label: { SelectCapsule(title: planet.goal.name, selected: parent == planet.id) }
                    .buttonStyle(PressableStyle())
                }
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.2)) { parent = nil }
                } label: { SelectCapsule(title: "Its own thing", selected: parent == nil) }
                .buttonStyle(PressableStyle())
            }
            .padding(.top, 12)
            if parent != nil {
                amount("Percent of the whole goal", value: Binding(get: { share > 0 ? share : min(freeShare, 25) }, set: { share = $0 }), in: 1...100, step: 5)
                    .padding(.top, 14)
            }
        }
    }

    // MARK: Big steps

    private var stepsCard: some View {
        MenuCard(padding: 17) {
            head("Big steps on the way", steps.isEmpty ? "optional" : "its moons")
            ForEach($steps) { $step in
                HStack(spacing: 10) {
                    MoonIcon(progress: 0, size: 18)
                    TextField("", text: $step.title, prompt: Text("A big step").foregroundColor(Theme.tertiaryText))
                        .font(.ui(15.5))
                        .foregroundColor(Theme.text)
                    Text("\(step.share)%").font(.ui(13)).foregroundColor(Theme.secondaryText).monospacedDigit()
                    Button {
                        let id = step.id
                        withAnimation(.easeInOut(duration: 0.2)) {
                            steps.removeAll { $0.id == id }
                            even()
                        }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(Theme.tertiaryText)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(step.title)")
                }
                .frame(minHeight: 44)
            }
            .padding(.top, 4)
            if steps.count < 6 {
                LinkButton(title: "Add a step", icon: "plus") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        steps.append(Step(title: "", share: steps.isEmpty ? 100 : 100 / steps.count))
                        even()
                    }
                }
            }
            if gemini.isOn { draftButton }
            if !first.isEmpty {
                HStack(spacing: 10) {
                    Text("First, today").font(.ui(14)).foregroundColor(Theme.secondaryText)
                    TextField("", text: $first).font(.ui(15.5)).foregroundColor(Theme.text)
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.menuPill.opacity(0.6)))
                .padding(.top, 8)
            }
            if let problem = problem {
                Text(problem)
                    .font(.ui(13.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
    }

    private var draftButton: some View {
        Button(action: draftSteps) {
            HStack(spacing: 8) {
                if work == nil { Image(systemName: "sparkles").font(.system(size: 13, weight: .bold)) } else { ProgressView().tint(Theme.hint).scaleEffect(0.8) }
                Text(work != nil ? "Thinking…" : steps.isEmpty ? "Draft them for me" : "Draft them again").font(.ui(15, .medium))
            }
            .foregroundColor(cleanTitle.isEmpty ? Theme.tertiaryText : Theme.hint)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(cleanTitle.isEmpty || work != nil)
        .accessibilityHint("Sends the goal's name to Gemini")
    }

    private func even() {
        let shares = GeminiClient.even(steps.map { GeminiClient.GoalSteps.Step(title: $0.title, share: $0.share) })
        for i in steps.indices { steps[i].share = shares[i].share }
    }

    private func draftSteps() {
        guard let client = gemini.client, !cleanTitle.isEmpty else { return }
        Haptics.light()
        titleFocused = false
        problem = nil
        work = Task {
            do {
                let found = try await client.goalSteps(for: cleanTitle, due: due)
                guard !Task.isCancelled else { return }
                Haptics.success()
                withAnimation(.easeInOut(duration: 0.25)) {
                    steps = found.steps.map { Step(title: $0.title, share: $0.share) }
                    first = found.first
                    if emoji.isEmpty, let one = found.emoji { emoji = one }
                }
            } catch is CancellationError {
            } catch {
                Haptics.warning()
                problem = error.localizedDescription + " Try again in a little while."
            }
            work = nil
        }
    }

    // MARK: Ending it

    @ViewBuilder private func endings(_ goal: GameGoal) -> some View {
        if goal.isOn && kind != "comet" {
            HStack(spacing: 11) {
                Button {
                    store.play(.sleep(goal: goal.id, day: today))
                    Navigator.shared.say("It's asleep. Wake it whenever you like.")
                    dismiss()
                } label: { ActionPill(title: "Put it to sleep", icon: "moon.zzz") }
                .buttonStyle(PressableStyle())
                Button {
                    Haptics.success()
                    store.play(.finish(goal: goal.id, day: today))
                    dismiss()
                } label: { ActionPill(title: "I finished it", icon: "flag.checkered") }
                .buttonStyle(PressableStyle())
            }
            .padding(.top, 2)
        }
        if goal.isOn && goal.worked == 0 {
            Button { sure = true } label: {
                Text("Delete this goal")
                    .font(.ui(16, .medium))
                    .foregroundColor(Theme.danger)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.menuCard))
            }
            .buttonStyle(PressableStyle())
        }
    }

    // MARK: Saving

    private func save() {
        guard !cleanTitle.isEmpty, !isFull else { return }
        let id = goal?.id ?? UUID().uuidString
        var old: [String: JSONValue] = [:]
        if goal != nil, case .object(let fields)? = store.data.game["goal/\(id)"] { old = fields }
        var value = old
        for key in ["measure", "target", "unit", "per", "due", "of", "share"] { value[key] = nil }
        value["title"] = .string(cleanTitle)
        value["emoji"] = .string(shown)
        value["kind"] = .string(kind)
        if value["made"] == nil { value["made"] = .string(today) }
        if kind == "comet" {
            value["target"] = .int(max(1, target > 0 ? target : 3))
            value["due"] = .string(goal?.due ?? Day.key(Day.add(6, to: Day.startOfWeek(Date()))))
        } else {
            value["measure"] = .string(measure)
            if measure != "finish" { value["target"] = .int(max(1, target > 0 ? target : measure == "count" ? 12 : 8)) }
            let what = unit.trimmingCharacters(in: .whitespacesAndNewlines)
            if measure == "count" && !what.isEmpty { value["unit"] = .string(what) }
            if measure == "habit" { value["per"] = .int(per) }
            if let due = due { value["due"] = .string(due) }
        }
        if kind == "planet" && value["word"] == nil { value["word"] = .string(store.newWord(for: cleanTitle)) }
        if kind == "moon", let parent = parent {
            value["of"] = .string(parent)
            value["share"] = .int(min(100, share > 0 ? share : min(freeShare, 25)))
        }
        if value["due"] != old["due"] { value["dueSet"] = .string(today) }
        var goals: [(id: String, goal: [String: JSONValue])] = [(id: id, goal: value)]
        let isNewPlanet = kind == "planet" && goal == nil
        if isNewPlanet && measure == "finish" {
            let real = steps.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            for step in GeminiClient.even(real.map { GeminiClient.GoalSteps.Step(title: $0.title.trimmingCharacters(in: .whitespacesAndNewlines), share: $0.share) }) {
                goals.append((id: UUID().uuidString, goal: ["title": .string(step.title), "emoji": .string(EmojiGuesser.emoji(for: step.title, fallback: "🌙")), "kind": .string("moon"),
                                                          "measure": .string("finish"), "made": .string(today), "of": .string(id), "share": .int(step.share)]))
            }
        }
        store.saveGoals(goals, first: isNewPlanet ? first : nil)
        Haptics.success()
        if goal == nil {
            let nav = Navigator.shared
            if isNewPlanet {
                nav.planetId = id
                nav.say("A new cloud of dust. It turns into something with your first two days of work.")
            } else if let parent = parent, kind == "moon" {
                nav.planetId = parent
            }
        }
        dismiss()
    }
}

// MARK: - A goal's own card

/// A moon or a comet, opened from its row: how far it is, its tasks, and what's next.
struct GoalSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let id: String
    var onEdit: (GoalRequest) -> Void
    var onOpen: (PlanTask, Date) -> Void
    var onFinish: (GameGoal) -> Void

    var body: some View {
        Group {
            if let game = store.game, let goal = game.goal(id) {
                content(goal, game)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationBackground { TintedSheet(color: Theme.accent) }
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
    }

    /// Goes away first, then does what was asked.
    private func after(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: action)
    }

    private func content(_ goal: GameGoal, _ game: GameView) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack {
                    Button { after { onEdit(GoalRequest(goal: goal)) } } label: {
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
                Group {
                    if goal.kind == "comet" { Text(goal.emoji).font(.system(size: 60)) } else { MoonIcon(progress: goal.progress, size: 96, asleep: goal.isAsleep) }
                }
                .frame(height: 100)
                Text(goal.title)
                    .font(AppFont.display(28))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                if let parent = goal.of.flatMap({ game.goal($0) }) {
                    Text("\(goal.share.map { "\(Int($0))% of" } ?? "Part of") \(parent.title)")
                        .font(.ui(14.5))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.top, 5)
                }
                Panel { HowFar(goal: goal) }.padding(.top, 20)
                if goal.isOn { tasks(goal).padding(.top, 12) }
                buttons(goal, game).padding(.top, 14)
                Color.clear.frame(height: 30)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func isDone(_ task: PlanTask) -> Bool {
        guard !task.isRepeating, let day = task.date.flatMap({ Day.date(fromKey: $0) }) else { return false }
        return store.status(of: task, on: day) == .done
    }

    /// What's open first, then the last few that are done.
    private func list(_ goal: GameGoal) -> [PlanTask] {
        let today = Day.key(Date())
        let all = goal.tasks.compactMap { UUID(uuidString: $0) }.compactMap { store.task(withId: $0) }.sorted { ($0.date ?? today) > ($1.date ?? today) }
        return Array((all.filter { !isDone($0) } + all.filter { isDone($0) }.prefix(3)).prefix(7))
    }

    private func tasks(_ goal: GameGoal) -> some View {
        Panel(spacing: 6) {
            PanelHead(title: "Tasks for it")
            ForEach(list(goal)) { task in
                let done = isDone(task)
                Button { after { onOpen(task, task.date.flatMap { Day.date(fromKey: $0) } ?? Date()) } } label: {
                    HStack(spacing: 11) {
                        CheckCircle(status: done ? .done : nil, size: 18)
                        Text(task.title)
                            .font(.ui(15.5))
                            .strikethrough(done, color: Theme.secondaryText)
                            .foregroundColor(done ? Theme.secondaryText : Theme.text)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        Text(task.isRepeating ? "repeats" : task.date.flatMap { Day.date(fromKey: $0) }.map { Day.shortTitle($0) } ?? "")
                            .font(.ui(13))
                            .foregroundColor(Theme.secondaryText)
                    }
                    .frame(minHeight: 42)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            SmallStepField(goal: goal.id).padding(.top, 4)
        }
    }

    @ViewBuilder private func buttons(_ goal: GameGoal, _ game: GameView) -> some View {
        if goal.isOn && goal.kind != "comet" {
            PanelButton(title: "I finished it", strong: true) { after { onFinish(goal) } }
        } else if goal.isAsleep {
            PanelButton(title: "Wake it up", strong: true) { store.play(.wake(goal: goal.id, day: Day.key(Date()))) }
        }
    }
}

// MARK: - A break

/// For exams, illness or a holiday.
struct RestSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var ends = true
    @State private var last = Day.add(6, to: Date())

    var body: some View {
        VStack(spacing: 14) {
            SheetHeader(title: "Take a break", onClose: { dismiss() }, onSave: save)
            Text("For exams, illness or a holiday. Your streak pauses, your planets stay awake, there are no check-ins, and your goals' dates move by as many days.")
                .font(.ui(15))
                .foregroundColor(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22)
            HStack(spacing: 8) {
                choice("Until \(GoalText.day(Day.key(last)))", on: ends) { ends = true }
                choice("Until I'm back", on: !ends) { ends = false }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            if ends {
                MenuCard(padding: 10) {
                    DatePicker("Last day", selection: $last, in: Day.start(Date())..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(Theme.accent)
                }
                .padding(.horizontal, 16)
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.height(600), .large])
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: { SelectCapsule(title: title, selected: on) }
        .buttonStyle(PressableStyle())
    }

    private func save() {
        store.play(.rest(from: Day.key(Date()), to: ends ? Day.key(last) : nil))
        Haptics.success()
        Navigator.shared.say("Enjoy it. Your planets stay awake.")
        dismiss()
    }
}

// MARK: - The level

/// What a level is, and how far the next probe is.
struct LevelSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let level = store.game?.level, probes = store.game?.probes.count ?? 0
        VStack(spacing: 0) {
            HStack {
                Spacer()
                CircleIconButton(systemName: "chevron.down", size: 46) { dismiss() }.accessibilityLabel("Close")
            }
            GoalRing(fraction: level.map { $0.have / max(0.1, $0.need) } ?? 0, size: 132, width: 11) {
                Text("\(level?.n ?? 0)").font(AppFont.number(56)).foregroundColor(Theme.text)
            }
            .padding(.top, -14)
            Text("Level \(level?.n ?? 0)").font(AppFont.display(28)).foregroundColor(Theme.text).padding(.top, 16)
            Text("\(GoalText.goodDays(level?.left ?? 0)) until the next probe.\(probes > 0 ? " \(GoalText.count(probes, "probe")) ready to go." : "")")
                .font(.ui(15.5))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 13) {
                line("circle.dashed", "Everything you finish earns points, for what it takes out of you.")
                line("sun.max", "Reach the day's bar and it was a good day. Half the bar is half a good day.")
                line("paperplane", "Five good days send a probe. What it finds stays on your planet for good.")
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.menuCard))
            .padding(.top, 24)
            Spacer(minLength: 0)
        }
        .padding(18)
        .presentationDetents([.height(560)])
        .presentationDragIndicator(.hidden)
        .presentationBackground { TintedSheet(color: Theme.accent) }
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
    }

    private func line(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium)).foregroundColor(Theme.hint).frame(width: 22)
            Text(text).font(.ui(15)).foregroundColor(Theme.softText).fixedSize(horizontal: false, vertical: true)
        }
    }
}
