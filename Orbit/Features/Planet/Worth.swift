import SwiftUI

/// On a task's card: what it's worth and why, which goal it's for, and what you got done if you stopped halfway.
struct WorthCard: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask
    let date: Date
    let status: TaskStatus?
    /// Closes the card and starts a new goal.
    var onNewGoal: () -> Void
    @State private var parting = false

    private var day: String { Day.key(date) }
    private var canPart: Bool { status == nil && day <= Day.key(Date()) }

    var body: some View {
        if let game = store.game, let price = game.price(of: task.id), status != .skipped {
            let paid = game.paid(for: task.id, on: day)
            MenuCard(padding: 19) {
                top(price, paid)
                if price.couldFill == true && status == nil {
                    Text("If this fills your day, make it five hours or longer. Then it counts as a good day and a half.")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                }
                MenuDivider().padding(.top, 13).padding(.bottom, 5)
                GoalLine(title: task.title, goal: store.goal(of: task.id)?.id, onPick: { store.setGoal($0, for: task.id) }, onNew: onNewGoal,
                         onPart: canPart && paid?.part == nil ? { parting = true } : nil)
                    .padding(.bottom, -8)
                if canPart, let paid = paid, let share = paid.part { partDone(paid, share) }
            }
            .sheet(isPresented: $parting) {
                PartSheet(task: task, day: day).environmentObject(store)
            }
            .onAppear {
                guard Demo.name == "part-game" else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { parting = true }
            }
        }
    }

    private func top(_ price: GameView.Price, _ paid: GameView.Paid?) -> some View {
        let done = status == .done
        let shown = done ? paid?.p ?? price.p : price.p
        return HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(price.big ? "1½" : "\(shown)")
                    .font(AppFont.display(29))
                    .foregroundColor(price.rough && !done ? Theme.secondaryText : Theme.text)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: shown)
                Text(price.big ? "good days" : shown == 1 ? "point" : "points")
                    .font(.ui(11.5))
                    .foregroundColor(Theme.secondaryText)
            }
            .frame(minWidth: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(price.why.isEmpty ? (price.rough ? "Nobody has looked at it yet" : "What it takes out of you") : price.why)
                    .font(.ui(15, .medium))
                    .foregroundColor(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(done && paid != nil ? (paid?.half == true ? "Half, because it's the second time that day" : "Paid") : price.big ? "It fills the whole day" : GoalText.source(of: price))
                    .font(.ui(13))
                    .foregroundColor(Theme.secondaryText)
            }
            Spacer(minLength: 0)
            if done {
                if let paid = paid, paid.felt == nil, paid.big != true {
                    HStack(spacing: 6) {
                        small("Harder") { store.play(.felt(day: day, id: task.id, harder: true)) }
                        small("Easier") { store.play(.felt(day: day, id: task.id, harder: false)) }
                    }
                }
            } else if !price.big {
                HStack(spacing: 6) {
                    step("minus", "One point less", price.p > 1) { set(price.p - 1, price) }
                    step("plus", "One point more", price.p < 10) { set(price.p + 1, price) }
                }
            }
        }
    }

    private func set(_ points: Int, _ price: GameView.Price) {
        store.play(.price(id: task.id, points: points, why: price.why, big: false, by: "you"))
    }

    private func small(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(title)
                .font(.ui(13.5, .semibold))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(Capsule().fill(Theme.menuPill))
        }
        .buttonStyle(PressableStyle())
    }

    private func step(_ icon: String, _ label: String, _ enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(enabled ? Theme.text : Theme.tertiaryText)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Theme.menuPill))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// Some of it was done, and paid for.
    private func partDone(_ paid: GameView.Paid, _ share: Double) -> some View {
        HStack(spacing: 14) {
            Text("+\(paid.p) so far, for about \(Int((share * 100).rounded()))%")
                .font(.ui(14))
                .foregroundColor(Theme.softText)
            Spacer(minLength: 0)
            LinkButton(title: "Change") { parting = true }
            LinkButton(title: "Take back") { store.play(.unpart(day: day, id: task.id)) }
        }
        .padding(.top, 8)
        .padding(.bottom, -8)
    }
}

/// Which goal something is for, with the likely one offered.
struct GoalLine: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let goal: String?
    var onPick: (String?) -> Void
    var onNew: () -> Void
    /// "I did part of it", where that makes sense.
    var onPart: (() -> Void)? = nil
    @State private var likely: String?

    var body: some View {
        let maybe = goal == nil ? store.game?.goal(likely) : nil
        VStack(alignment: .leading, spacing: 0) {
            line(maybe)
            if maybe != nil, let onPart = onPart { LinkButton(title: "I did part of it", action: onPart) }
        }
        .task(id: title) {
            guard goal == nil else { return }
            likely = await store.look(at: title, minutes: 15).goal
        }
    }

    private func line(_ maybe: GameGoal?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "flag").font(.system(size: 13.5, weight: .medium)).foregroundColor(Theme.softText).frame(width: 19)
            GoalMenu(goal: goal, onPick: onPick, onNew: onNew) {
                HStack(spacing: 5) {
                    Text(store.game?.goal(goal)?.name ?? "Not for a goal").font(.ui(15.5)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9.5, weight: .semibold)).foregroundColor(Theme.tertiaryText)
                }
                .foregroundColor(goal == nil ? Theme.softText : Theme.text)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            if maybe == nil, let onPart = onPart { LinkButton(title: "I did part of it", action: onPart).fixedSize() }
            if let found = maybe {
                Button {
                    Haptics.success()
                    onPick(found.id)
                } label: {
                    Text("\(found.name)?")
                        .font(.ui(13.5, .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .frame(maxWidth: 170)
                        .fixedSize(horizontal: true, vertical: false)
                        .background(Capsule().strokeBorder(Theme.hint, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("It's for \(found.title)")
            }
        }
    }
}

/// The goals to pick from: what's growing now with its big steps, and this week's.
struct GoalMenu<Label: View>: View {
    @EnvironmentObject var store: AppStore
    let goal: String?
    var onPick: (String?) -> Void
    /// Offers a new goal too, where there's a way to get to it.
    var onNew: (() -> Void)?
    @ViewBuilder var label: () -> Label

    var body: some View {
        Menu {
            ForEach(store.game?.openGoals ?? []) { one in
                Button { pick(one.id) } label: {
                    if one.id == goal { SwiftUI.Label(one.name, systemImage: "checkmark") } else { Text(one.of == nil ? one.name : "    \(one.name)") }
                }
            }
            Divider()
            if goal != nil { Button("No goal") { pick(nil) } }
            if let onNew = onNew { Button(action: onNew) { SwiftUI.Label("New goal", systemImage: "plus") } }
        } label: { label() }
    }

    private func pick(_ id: String?) {
        Haptics.selection()
        onPick(id)
    }
}

/// Stopping early still pays, for the work that went in.
struct PartSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gemini = Gemini.shared
    let task: PlanTask
    let day: String

    @State private var said = ""
    @State private var share: Double?
    @State private var work: Task<Void, Never>?
    @State private var problem: String?
    @FocusState private var focused: Bool

    private static let shares: [(Double, String)] = [(0.25, "A little"), (0.5, "About half"), (0.8, "Most of it")]
    private var clean: String { said.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Gemini can tell from the words.
    private var canGuess: Bool { gemini.isOn && !clean.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeader(title: "What did you get done?", canSave: work == nil && (share != nil || canGuess), onClose: { dismiss() }, onSave: save)
                .padding(.horizontal, -18)
            TextField("", text: $said, prompt: Text("“Wrote the intro, stuck on the results”").foregroundColor(Theme.tertiaryText), axis: .vertical)
                .font(.ui(16.5))
                .foregroundColor(Theme.text)
                .lineLimit(2...4)
                .focused($focused)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.menuCard))
            HStack(spacing: 8) {
                ForEach(PartSheet.shares, id: \.0) { value, title in
                    Button {
                        Haptics.selection()
                        share = share == value ? nil : value
                    } label: { SelectCapsule(title: title, selected: share == value) }
                    .buttonStyle(PressableStyle())
                }
            }
            if work != nil {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.hint)
                    Text("Thinking…").font(.ui(14)).foregroundColor(Theme.secondaryText)
                }
            } else {
                Text(problem ?? (gemini.isOn ? "Leave the size open and Gemini works it out from what you wrote. You get that share of the points, even for an hour that went nowhere." : "You get that share of the points, even for an hour that went nowhere."))
                    .font(.ui(13.5))
                    .foregroundColor(problem == nil ? Theme.secondaryText : Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .presentationDetents([.height(330), .large])
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = !Demo.isActive } }
        .onDisappear { work?.cancel() }
    }

    private func save() {
        if let share = share { return finish(share) }
        guard let client = gemini.client, !clean.isEmpty else { return }
        problem = nil
        let words = clean
        work = Task {
            do {
                let found = try await client.share(of: task.title, minutes: task.minutes, said: words)
                guard !Task.isCancelled else { return }
                finish(found)
            } catch is CancellationError {
            } catch {
                Haptics.warning()
                problem = error.localizedDescription + " Pick how much it was instead."
            }
            work = nil
        }
    }

    private func finish(_ share: Double) {
        Haptics.success()
        store.play(.part(day: day, id: task.id, share: share, said: clean))
        dismiss()
    }
}
