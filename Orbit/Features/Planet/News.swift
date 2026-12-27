import SwiftUI

// What the game has to say when something happens: a new level, a full moon, a world that showed itself, or what a task just paid.

/// Covers the screen when there's something to celebrate. One thing at a time.
struct NewsPage: View {
    @EnvironmentObject var store: AppStore
    let game: GameView
    @ObservedObject private var nav = Navigator.shared
    @State private var arrived = false

    /// Whether there's anything to say. On the Planet tab a new stage has its own place under the planet.
    static func hasNews(_ game: GameView, on tab: MainTab) -> Bool {
        game.news.contains { news in
            switch news.type {
            case "level": return true
            case "done": return game.goal(news.goal) != nil
            default: return tab != .planet && (news.n == 4 || news.n == 8) && game.planets.contains { $0.id == news.goal }
            }
        }
    }

    private var levels: [GameView.News] { game.news.filter { $0.type == "level" } }
    private var done: (news: GameView.News, goal: GameGoal)? {
        game.news.lazy.filter { $0.type == "done" }.compactMap { news in game.goal(news.goal).map { (news: news, goal: $0) } }.first
    }
    private var world: GameView.News? { game.news.first { news in news.type == "stage" && (news.n == 4 || news.n == 8) && game.planets.contains { $0.id == news.goal } } }

    /// Where a probe would go: the planet in front, or the one that's growing.
    private var target: GamePlanet? {
        game.planets.first { $0.id == nav.planetId && !$0.goal.isAsleep } ?? game.planets.first { $0.goal.isOn }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScreenBackground(top: Theme.purpleTop, reach: 0.62)
            Group {
                if let level = levels.last {
                    levelUp(level.n ?? game.level.n)
                } else if let done = done {
                    finished(done.goal, done.news.key)
                } else if let world = world {
                    changed(world)
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 560, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .scaleEffect(arrived ? 1 : 0.96)
            CircleIconButton(systemName: "xmark", size: 46) { close() }
                .accessibilityLabel("Close")
                .padding(.trailing, 16)
                .padding(.top, 8)
        }
        .onAppear {
            Haptics.success()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { arrived = true }
        }
        .accessibilityAddTraits(.isModal)
    }

    private func close() {
        if !levels.isEmpty { return seen(levels.map { $0.key }) }
        if let done = done { return seen([done.news.key]) }
        if let world = world { seen([world.key]) }
    }

    private func seen(_ keys: [String]) { withAnimation(.easeInOut(duration: 0.3)) { store.play(.seen(keys)) } }

    /// Off to the Planet tab, to send what was just earned.
    private func launch(_ keys: [String]) {
        if let target = target {
            nav.planetId = target.id
            nav.launching = true
        } else {
            nav.newGoal = GoalRequest(kind: "planet")
        }
        nav.settings = nil
        nav.go(.planet)
        seen(keys)
    }

    // MARK: A new level

    private struct Best: Identifiable {
        let id: String
        let points: Int
        let title: String
        let line: String
    }

    /// The best three things of today, which made it happen.
    private var best: [Best] {
        let day = game.today.score.day
        let found: [Best] = game.paid.compactMap { key, paid in
            guard key.hasPrefix(day + "|"), let id = UUID(uuidString: String(key.dropFirst(day.count + 1))), let thing = store.titleAndMinutes(of: id) else { return nil }
            let why = game.price(of: id)?.why ?? ""
            return Best(id: key, points: paid.p, title: thing.title, line: why.isEmpty ? "\(Day.longDuration(thing.minutes)) of work" : why)
        }
        return Array(found.sorted { $0.points == $1.points ? $0.title < $1.title : $0.points > $1.points }.prefix(3))
    }

    private func levelUp(_ level: Int) -> some View {
        let list = best, probes = levels.count
        return VStack(spacing: 0) {
            Spacer(minLength: 40)
            ZStack {
                Circle().fill(Theme.card)
                Circle().strokeBorder(Theme.accent, lineWidth: 12)
                Text("\(level)")
                    .font(AppFont.number(92))
                    .foregroundColor(Theme.text)
                    .minimumScaleFactor(0.5)
            }
            .frame(width: 172, height: 172)
            Text("Level up")
                .font(AppFont.display(35))
                .foregroundColor(Theme.text)
                .padding(.top, 24)
            Text(game.today.score.points > 0 ? "You reached level \(level) with \(GoalText.count(game.today.score.points, "point")) today" : "You reached level \(level)")
                .font(.ui(16))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            if !list.isEmpty {
                Panel(spacing: 14) { ForEach(list) { row($0) } }.padding(.top, 26)
            }
            earned(probes).padding(.top, 13)
            Spacer(minLength: 20)
            endButtons(target == nil ? "Start a planet" : probes > 1 ? "Launch them" : "Launch it", keys: levels.map { $0.key })
        }
    }

    private func row(_ thing: Best) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("+\(thing.points)")
                .font(AppFont.number(18))
                .foregroundColor(Theme.text)
                .frame(width: 34, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(thing.title).font(.ui(16, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                Text(thing.line).font(.ui(14)).foregroundColor(Theme.secondaryText).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func earned(_ probes: Int) -> some View {
        Panel(tinted: true) {
            HStack(spacing: 16) {
                ProbeGlyph(size: 46).foregroundColor(Theme.hint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("You earned \(probes > 1 ? "\(probes) probes" : "a probe")").font(AppFont.display(21)).foregroundColor(Theme.text)
                    Text(target != nil ? "What \(probes > 1 ? "they bring" : "it brings") stays on your planet for good." : probes > 1 ? "They need a planet to fly to. A long goal makes one." : "It needs a planet to fly to. A long goal makes one.")
                        .font(.ui(14.5))
                        .foregroundColor(Theme.softText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: A goal that's done, a planet that changed

    private func finished(_ goal: GameGoal, _ key: String) -> some View {
        let moon = goal.kind == "moon"
        return VStack(spacing: 0) {
            Spacer()
            if moon { MoonIcon(progress: 100, size: 150) } else { Text(goal.emoji).font(.system(size: 96)) }
            Text(goal.title)
                .font(AppFont.display(33))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .padding(.top, 28)
            Text(moon ? "The moon is full, and a probe came with it." : "You did it this week. That's half a good day extra.")
                .font(.ui(16))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Spacer()
            if moon {
                endButtons(target == nil ? "Start a planet" : "Launch the probe", keys: [key])
            } else {
                PanelButton(title: "Nice", strong: true) { seen([key]) }.padding(.bottom, 24)
            }
        }
    }

    private func changed(_ news: GameView.News) -> some View {
        let planet = game.planets.first { $0.id == news.goal }
        return VStack(spacing: 0) {
            Spacer()
            if let planet = planet { PlanetPicture(planet: planet, size: 230) }
            Text(news.n == 8 ? "It's finished" : planet.map { $0.stages[3] } ?? "First water")
                .font(AppFont.display(33))
                .foregroundColor(Theme.text)
                .padding(.top, 24)
            Text(news.n == 8 ? "“\(planet?.goal.title ?? "")” is done, and its planet is yours for good." : "The planet for “\(planet?.goal.title ?? "")” just showed what it is.")
                .font(.ui(16))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Spacer()
            PanelButton(title: "Go and look", strong: true) {
                nav.planetId = news.goal
                nav.settings = nil
                nav.go(.planet)
            }
            .padding(.bottom, 24)
        }
    }

    private func endButtons(_ title: String, keys: [String]) -> some View {
        VStack(spacing: 4) {
            PanelButton(title: title, strong: true) { launch(keys) }
            Button("Keep it for later") {
                Haptics.light()
                seen(keys)
            }
            .font(.ui(16, .medium))
            .foregroundColor(Theme.text)
            .frame(height: 48)
        }
        .padding(.bottom, 8)
    }
}

/// Above the tab bar: what a task just paid, and whether it was harder than that. Also short lines like "Added to today".
struct BottomNote: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var nav = Navigator.shared

    var body: some View {
        VStack(spacing: 8) {
            if let text = nav.message {
                Text(text)
                    .font(.ui(14, .medium))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(card)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { nav.message = nil } }
            }
            if let just = store.justPaid, let game = store.game, let paid = game.paid(for: just.id, on: just.day), paid.part == nil {
                line(just, paid, game).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: nav.message)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.justPaid)
        .task(id: store.justPaid) {
            guard store.justPaid != nil else { return }
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !Task.isCancelled && !Demo.isActive { store.justPaid = nil }
        }
        .task(id: nav.message) {
            guard let text = nav.message else { return }
            try? await Task.sleep(nanoseconds: UInt64(min(7, 2.4 + Double(text.count) * 0.05) * 1_000_000_000))
            if !Task.isCancelled { nav.message = nil }
        }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(Theme.elevated)
            .shadow(color: Color.black.opacity(0.18), radius: 16, x: 0, y: 6)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.elevatedBorder, lineWidth: 1))
    }

    private func line(_ just: AppStore.JustPaid, _ paid: GameView.Paid, _ game: GameView) -> some View {
        HStack(spacing: 10) {
            Text("+\(paid.p)")
                .font(AppFont.number(20))
                .foregroundColor(Theme.hint)
            Text(text(paid, just.day, game.today.score))
                .font(.ui(14))
                .foregroundColor(Theme.softText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if paid.felt == nil && paid.big != true {
                felt("Harder", true, just)
                felt("Easier", false, just)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, paid.felt == nil && paid.big != true ? 7 : 18)
        .frame(height: 48)
        .background(card)
        .accessibilityElement(children: .contain)
    }

    private func text(_ paid: GameView.Paid, _ day: String, _ today: GameView.Score) -> String {
        if paid.big == true { return "A big day" }
        guard day == today.day else { return "Points added" }
        if today.points >= today.bar { return "A good day ✨" }
        // The first thing of the day pays two more.
        return "\(today.count == 1 ? "+2 for starting · " : "")\(today.points) of \(today.bar)"
    }

    private func felt(_ title: String, _ harder: Bool, _ just: AppStore.JustPaid) -> some View {
        Button {
            Haptics.selection()
            store.play(.felt(day: just.day, id: just.id, harder: harder))
            store.justPaid = nil
            nav.say(harder ? "One point more, and it's worth more from now on" : "It's worth one point less from now on")
        } label: {
            Text(title)
                .font(.ui(13.5, .semibold))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Theme.menuPill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(harder ? "It was harder than that" : "It was easier than that")
    }
}
