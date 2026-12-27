import SwiftUI

/// The Planet tab: every long goal is a planet that grows as the goal gets done. Here you see how far it is, send probes,
/// and find the next small thing to do for it.
struct PlanetView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var cloud: SyncEngine
    @Environment(\.colorScheme) private var scheme
    /// Points the timer at a task, and starts it if asked to.
    var onFocus: (PlanTask, Bool) -> Void
    var onRunSteps: (PlanTask, [Subtask]) -> Void

    @ObservedObject private var nav = Navigator.shared
    @ObservedObject private var stage = PlanetStage.shared
    @State private var id = UUID()
    @State private var shown = false
    @State private var probe: String?
    @State private var editor: GoalRequest?
    @State private var card: GoalTarget?
    @State private var detail: DetailContext?
    @State private var resting = false
    @State private var showLevel = false
    @State private var confetti = 0

    private struct GoalTarget: Identifiable { let id: String }

    /// How far along the drawing is when each stage begins, so a new one can grow in front of you.
    private static let grownAt: [Double] = [0, 0, 12, 25, 38, 52, 65, 79, 94]

    var body: some View {
        // With the system's bar, PlanetTab is the page around this one.
        if #available(iOS 26.0, *), NativeBar.isOn { page.toolbar { buttons } } else { page }
    }

    // MARK: What's in the sky

    /// Growing ones first, then finished ones, then the ones asleep.
    private func sky(_ game: GameView) -> [GamePlanet] {
        let rank = ["on": 0, "done": 1, "asleep": 2]
        return game.planets.enumerated().sorted { a, b in
            let x = rank[a.element.goal.state] ?? 3, y = rank[b.element.goal.state] ?? 3
            return x == y ? a.offset < b.offset : x < y
        }.map { $0.element }
    }

    private func current(_ game: GameView) -> GamePlanet? {
        let all = sky(game)
        return all.first { $0.id == nav.planetId } ?? all.first
    }

    /// The newest stage of this planet that hasn't been looked at yet.
    private func newest(_ game: GameView, _ planet: GamePlanet?) -> GameView.News? {
        guard let planet = planet else { return nil }
        return game.news.filter { $0.type == "stage" && $0.goal == planet.id }.last
    }

    // MARK: The page

    private var page: some View {
        ZStack(alignment: .top) {
            ScreenBackground(top: Theme.purpleTop, reach: 0.46)
            if let game = store.game {
                content(game)
            }
            TopFade(color: Theme.purpleTop, header: 44).zIndex(1)
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .modifier(SettingsDoor(tab: .planet))
        .onAppear {
            shown = true
            stage.take(id)
            stage.onPicked = { find in picked(find) }
            stage.onNoRoom = {
                probe = nil
                nav.say("There's no room for a probe right now")
            }
            show()
            openRequest(nav.newGoal)
            demo()
        }
        .onDisappear {
            shown = false
            stage.leave(id)
        }
        .onChange(of: store.game) { _ in show() }
        .onChange(of: nav.planetId) { _ in
            probe = nil
            show()
        }
        .onChange(of: scheme) { _ in show() }
        .onChange(of: stage.isDrawn) { _ in launchIfAsked() }
        .onChange(of: nav.launching) { _ in launchIfAsked() }
        .onChange(of: stage.spots) { spots in
            guard Demo.name == "planet-found", !spots.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { stage.pick(0) }
        }
        .onReceive(nav.$newGoal) { if shown { openRequest($0) } }
        .sheet(item: $editor) { request in
            GoalEditor(request: request).environmentObject(store)
        }
        .sheet(item: $card) { target in
            GoalSheet(id: target.id, onEdit: edit, onOpen: open, onFinish: finish).environmentObject(store)
        }
        .sheet(item: $detail) { ctx in
            TaskDetailSheet(taskId: ctx.taskId, date: ctx.date, onCelebrate: { confetti += 1 }, onStart: { onFocus($0, true) }, onRunSteps: onRunSteps)
                .environmentObject(store)
        }
        .sheet(isPresented: $resting) { RestSheet().environmentObject(store) }
        .sheet(isPresented: $showLevel) { LevelSheet().environmentObject(store) }
    }

    private func content(_ game: GameView) -> some View {
        let planet = current(game), news = newest(game, planet)
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    window(game, planet, big: news?.n == 4)
                    if let planet = planet {
                        if let news = news, news.n == 4 {
                            reveal(planet, news)
                        } else {
                            title(game, planet)
                            newsCard(game, planet, news)
                            cards(game, planet)
                        }
                    } else {
                        first
                        TodayPanel(game: game, onOpen: open)
                    }
                    if news?.n != 4 { lastCards(game, planet) }
                    Color.clear.frame(height: NativeBar.room(120))
                }
                .padding(.horizontal, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .pinnedHeader { header(game).padding(.horizontal, 16) }
            .onAppear {
                guard Demo.name == "planet-scroll" || Demo.name == "planet-more" else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(Demo.name == "planet-more" ? "week" : "cards", anchor: .top) }
            }
        }
    }

    // MARK: The planet

    private func window(_ game: GameView, _ planet: GamePlanet?, big: Bool) -> some View {
        let all = sky(game), at = planet.flatMap { p in all.firstIndex { $0.id == p.id } } ?? 0
        return ZStack {
            PlanetWindow()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(planet.map { "The planet for \($0.goal.title)" } ?? "A cloud of dust")
                .accessibilityAddTraits(.isImage)
                .overlay(alignment: .topLeading) { if probe != nil { LandingSpots(names: stage.spots) } }
                .padding(.horizontal, -16)
                .opacity(stage.isDrawn ? 1 : 0)
                .animation(.easeOut(duration: 0.4), value: stage.isDrawn)
            if !stage.isDrawn && !stage.isBroken { ComingIntoView().transition(.opacity) }
            if stage.isBroken { PanelText("This iPhone can't draw the planet. It keeps growing all the same.").multilineTextAlignment(.center).padding(40) }
            if probe == nil && stage.flying == nil && !big {
                if at > 0 { neighbour(all[at - 1], .leading) }
                if at + 1 < all.count { neighbour(all[at + 1], .trailing) }
            }
        }
        .frame(height: big ? 412 : 330)
        .overlay(alignment: .bottom) { hint.padding(.bottom, 6) }
        .background(GeometryReader { geo in
            // Out of sight, it rests.
            Color.clear.onChange(of: geo.frame(in: .global).maxY > 40) { visible in if shown { stage.pause(!visible) } }
        })
        .accessibilityElement(children: .contain)
    }

    /// The next planet over, peeking in from the side.
    private func neighbour(_ planet: GamePlanet, _ side: Alignment) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.25)) { nav.planetId = planet.id }
        } label: {
            PlanetPicture(planet: planet, size: 108)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .offset(x: side == .leading ? -68 : 68, y: 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side)
        .accessibilityLabel("Show \(planet.goal.title)")
    }

    /// What a probe just found.
    @ViewBuilder private var hint: some View {
        if let found = stage.landed {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(found.name).font(AppFont.display(19)).foregroundColor(Theme.text)
                    Text(found.asleep ? "It wakes up when this world does." : found.grew ? "It grew. It stays that way for good." : "It stays here for good.")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                }
                PanelButton(title: "Nice", wide: false) {
                    withAnimation(.easeInOut(duration: 0.25)) { stage.landed = nil }
                    stage.back()
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(Capsule().fill(Theme.elevated).shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 5))
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    private func title(_ game: GameView, _ planet: GamePlanet) -> some View {
        VStack(spacing: 6) {
            Text(planet.goal.title)
                .font(AppFont.display(28))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(line(for: planet))
                .font(.ui(14.5))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
            launchButton(game, planet).padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    private func line(for planet: GamePlanet) -> String {
        if probe != nil && !stage.spots.isEmpty { return "Pick a spot. What's there is a surprise." }
        if let craft = stage.flying, stage.landed == nil { return "\(craft) is on its way" }
        var parts = [planet.secret ? "A secret world" : "\(planet.name), \(planet.kind)"]
        if planet.goal.isAsleep { parts.append(planet.goal.ended.map { "asleep since \(GoalText.day($0))" } ?? "asleep") } else { parts.append("stage \(planet.stage) of 8") }
        if planet.quiet { parts.append("quiet") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func launchButton(_ game: GameView, _ planet: GamePlanet) -> some View {
        if probe != nil {
            PanelButton(title: "Not now", wide: false) {
                stage.stop()
                withAnimation { probe = nil }
            }
        } else if stage.flying == nil && !game.probes.isEmpty && !planet.goal.isAsleep && !stage.isBroken {
            Button(action: launch) {
                HStack(spacing: 8) {
                    ProbeGlyph(size: 19)
                    Text(game.probes.count == 1 ? "Launch a probe" : "Launch a probe (\(game.probes.count))").font(.ui(16, .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .frame(height: 48)
                .background(Capsule().fill(Theme.button))
                .overlay(Capsule().stroke(Theme.buttonBorder, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .disabled(!stage.isDrawn)
        }
    }

    // MARK: Its cards

    @ViewBuilder private func newsCard(_ game: GameView, _ planet: GamePlanet, _ news: GameView.News?) -> some View {
        if let news = news, let n = news.n {
            notice(planet.stages[min(planet.stages.count, max(1, n)) - 1], PlanetView.stageNews[n] ?? "", button: n == 8 ? "Wonderful" : "Keep growing it") { seen(game, planet) }
        } else if planet.goal.isAsleep {
            notice("It's asleep", "Everything on it is still here. Wake it whenever you want to go on.", button: "Wake it up",
                   enabled: game.planets.filter { $0.goal.isOn }.count < 2) { store.play(.wake(goal: planet.id, day: Day.key(Date()))) }
        } else if planet.quiet {
            notice("It's quiet here", "Nothing has happened for this goal in a week. Nothing is lost, and anything you do for it wakes this world up again.")
        }
    }

    private static let stageNews: [Int: String] = [
        2: "It's taking shape. Probes can bring things for its sky now.",
        3: "It's solid. Probes can land, but what they bring stays asleep until this world wakes up.",
        5: "A quarter of the way there.",
        6: "Almost halfway there, and it shows.",
        7: "Most of it is done. It glows in the dark now.",
        8: "It's finished, and it stays in your sky for good. Three probes are waiting for you.",
    ]

    private func notice(_ title: String, _ text: String, button: String? = nil, enabled: Bool = true, action: @escaping () -> Void = {}) -> some View {
        Panel(tinted: true, spacing: 8) {
            Text(title).font(AppFont.display(21)).foregroundColor(Theme.text)
            PanelText(text)
            if let button = button { PanelButton(title: button, strong: true, enabled: enabled, action: action).padding(.top, 4) }
        }
    }

    private func seen(_ game: GameView, _ planet: GamePlanet) {
        let keys = game.news.filter { $0.type == "stage" && $0.goal == planet.id }.map { $0.key }
        withAnimation(.easeInOut(duration: 0.35)) { store.play(.seen(keys)) }
    }

    /// First water: the moment a planet shows what it is.
    private func reveal(_ planet: GamePlanet, _ news: GameView.News) -> some View {
        VStack(spacing: 14) {
            Text("It's \(planet.kind)")
                .font(AppFont.display(36))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
            Text("This is \(planet.name). It has been one since the day you named this goal.\(planet.finds.isEmpty ? "" : " Everything that was asleep is waking up.")")
                .font(.ui(16))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            StageTrack(planet: planet).padding(.horizontal, 20).padding(.vertical, 10)
            PanelButton(title: "Keep growing it", strong: true) {
                if let game = store.game { seen(game, planet) }
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private func cards(_ game: GameView, _ planet: GamePlanet) -> some View {
        Color.clear.frame(height: 0).id("cards")
        TodayPanel(game: game, onOpen: open)
        if let note = game.checkIn { CheckInCard(note: note) }
        progressPanel(planet)
        if planet.goal.isOn { NextPanel(planet: planet, game: game, onOpen: open) }
        stepsPanel(game, planet)
    }

    private func progressPanel(_ planet: GamePlanet) -> some View {
        Panel {
            StageTrack(planet: planet)
            HStack(alignment: .firstTextBaseline) {
                Text(planet.stages[max(0, planet.stage - 1)]).font(.ui(16, .semibold)).foregroundColor(Theme.text)
                Spacer()
                if planet.stage < planet.stages.count {
                    Text("Next: \(planet.stage == 3 ? "its secret" : planet.stages[planet.stage])").font(.ui(14)).foregroundColor(Theme.secondaryText)
                }
            }
            PanelText(planet.stage >= planet.stages.count ? "Everything it could become." : planet.goal.isOn ? "Comes \(planet.next.hasPrefix("at") || planet.next.hasPrefix("when") ? planet.next : "after \(planet.next)")." : "It waits right where it is.")
            if !planet.goal.isAsleep {
                MenuDivider().padding(.vertical, 2)
                HowFar(goal: planet.goal)
            }
        }
    }

    private func stepsPanel(_ game: GameView, _ planet: GamePlanet) -> some View {
        let steps = game.moons.filter { $0.of == planet.id }
        return Panel {
            PanelHead(title: "Big steps", value: steps.isEmpty ? "" : "\(steps.filter { $0.isDone }.count) of \(steps.count) done")
            if steps.isEmpty { PanelText("Each big step is a moon. Finishing one sends a probe.") }
            ForEach(steps) { goal in GoalRow(goal: goal) { card = GoalTarget(id: goal.id) } }
            if planet.goal.isOn {
                LinkButton(title: "Add a step", icon: "plus") { edit(GoalRequest(kind: "moon", of: planet.id)) }.padding(.vertical, -6)
            }
        }
    }

    @ViewBuilder private func lastCards(_ game: GameView, _ planet: GamePlanet?) -> some View {
        week(game).padding(.top, 8).id("week")
        if let planet = planet {
            FindsPanel(planet: planet) { find in
                stage.look(at: find.k)
                Haptics.light()
            }
        }
        others(game)
        if game.planets.count > 1 { skyPanel(game, planet) }
    }

    /// This week's small goals.
    private func week(_ game: GameView) -> some View {
        let start = Day.key(Day.startOfWeek(Date()))
        let list = game.comets.filter { $0.isOn || $0.made >= start }
        return VStack(alignment: .leading, spacing: 10) {
            Pill(icon: nil, text: "THIS WEEK", color: Theme.chipSelected, count: list.isEmpty ? nil : list.count, large: true)
            ForEach(list) { goal in CometRow(goal: goal) { card = GoalTarget(id: goal.id) } }
            if list.count < 3 {
                DashedSlot(placeholder: list.isEmpty ? "Something small for this week" : "One more for this week") { edit(GoalRequest(kind: "comet")) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Goals that aren't a step of any planet.
    @ViewBuilder private func others(_ game: GameView) -> some View {
        let ids = Set(game.planets.map { $0.id })
        let list = game.moons.filter { goal in goal.of.map { !ids.contains($0) } ?? true }
        if !list.isEmpty {
            Panel {
                PanelHead(title: "Other goals")
                ForEach(list) { goal in GoalRow(goal: goal) { card = GoalTarget(id: goal.id) } }
            }
        }
    }

    private func skyPanel(_ game: GameView, _ planet: GamePlanet?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your sky").font(AppFont.display(21)).foregroundColor(Theme.text).padding(.leading, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(sky(game)) { p in
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.25)) { nav.planetId = p.id }
                        } label: {
                            VStack(spacing: 3) {
                                PlanetPicture(planet: p, size: 84)
                                Text(p.goal.title).font(.ui(13, .semibold)).foregroundColor(Theme.text).lineLimit(1)
                                Text(p.goal.isOn ? "\(Int(p.goal.progress))%" : p.goal.isDone ? "finished" : "asleep").font(.ui(12)).foregroundColor(Theme.secondaryText)
                            }
                            .padding(.vertical, 8)
                            .frame(width: 118)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(p.id == planet?.id ? Theme.card : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    /// Nothing here yet: what a planet is, and the way to the first one.
    private var first: some View {
        VStack(spacing: 12) {
            Text("What do you want to get done?")
                .font(AppFont.display(28))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
            Text("Name something that takes months, like finishing a degree or writing a book. It becomes a planet of its own. It starts as dust, and every bit of work makes it grow.")
                .font(.ui(15.5))
                .foregroundColor(Theme.softText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            PrimaryButton(title: "Start my first planet") { edit(GoalRequest(kind: "planet")) }
                .padding(.top, 6)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    // MARK: Header

    @available(iOS 26.0, *)
    @ToolbarContentBuilder private var buttons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showLevel = true } label: { levelLabel }
                .tint(Theme.text)
                .accessibilityHint("Shows how far the next probe is")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu { menu } label: { Image(systemName: "ellipsis") }
                .tint(Theme.text)
                .accessibilityLabel("More")
            Button { edit(GoalRequest()) } label: { Image(systemName: "plus") }
                .tint(Theme.text)
                .accessibilityLabel("New goal")
        }
    }

    private func header(_ game: GameView) -> some View {
        HStack {
            Button { showLevel = true } label: {
                levelLabel
                    .padding(.horizontal, 10)
                    .frame(height: 44)
                    .contentShape(Capsule())
                    .liquidGlass(in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            MenuPlusCapsule(menu: { menu }, onPlus: { edit(GoalRequest()) })
        }
        .frame(height: 44)
    }

    private var levelLabel: some View {
        let level = store.game?.level
        return HStack(spacing: 9) {
            GoalRing(fraction: level.map { $0.have / max(0.1, $0.need) } ?? 0, size: 24, width: 4)
            Text("Level \(level?.n ?? 0)").font(.ui(16.5, .semibold)).foregroundColor(Theme.text).lineLimit(1)
        }
        .padding(.horizontal, 4)
        .fixedSize()
    }

    @ViewBuilder private var menu: some View {
        if let game = store.game {
            let today = Day.key(Date())
            if let planet = current(game) {
                Button { edit(GoalRequest(goal: planet.goal)) } label: { Label("Edit this goal", systemImage: "pencil") }
                if planet.goal.isOn { Button { finish(planet.goal) } label: { Label("I finished this goal", systemImage: "flag.checkered") } }
                Divider()
            }
            if cloud.isOn {
                Button { ask(ClaudeLink.prices) } label: { Label(game.unpriced.isEmpty ? "Ask Claude for points" : "Ask Claude for points (\(game.unpriced.count))", systemImage: "sparkles") }
                Button { ask(ClaudeLink.checkIn) } label: { Label("Check in with Claude now", systemImage: "moon.stars") }
                Divider()
            }
            if game.rest != nil {
                Button {
                    store.play(.back(day: today))
                    nav.say("Welcome back. The bar starts low.")
                } label: { Label("I'm back", systemImage: "play") }
            } else {
                Button { resting = true } label: { Label("Take a break", systemImage: "leaf") }
            }
        }
        Button { nav.settings = .planet } label: { Label("Settings", systemImage: "gearshape") }
    }

    private func ask(_ question: String) { ClaudeLink.ask(question, cloud: cloud) { nav.say($0) } }

    // MARK: Doing things

    private func show() {
        guard let game = store.game else { return }
        let planet = current(game), news = newest(game, planet)
        let from = news?.n.map { PlanetView.grownAt[min(8, max(0, $0))] - 3 }
        stage.show(planet.map { PlanetStage.Sight($0) } ?? .dust, dark: scheme == .dark, from: from)
        launchIfAsked()
    }

    private func edit(_ request: GoalRequest) {
        Haptics.light()
        editor = request
    }

    private func openRequest(_ request: GoalRequest?) {
        guard let request = request else { return }
        editor = request
        DispatchQueue.main.async { nav.newGoal = nil }
    }

    private func open(_ task: PlanTask, _ day: Date) { detail = DetailContext(taskId: task.id, date: day) }

    private func finish(_ goal: GameGoal) {
        store.play(.finish(goal: goal.id, day: Day.key(Date())))
        Haptics.success()
        confetti += 1
    }

    /// Came here to send one, from the level-up page: go as soon as there's something to see.
    private func launchIfAsked() {
        guard nav.launching, shown, stage.isDrawn else { return }
        DispatchQueue.main.async {
            guard nav.launching else { return }
            nav.launching = false
            launch()
        }
    }

    private func launch() {
        guard let game = store.game, let key = game.probes.first, current(game) != nil, stage.flying == nil else { return }
        Haptics.medium()
        withAnimation(.easeInOut(duration: 0.25)) { probe = key }
        stage.choose()
    }

    /// Saved the moment it's picked, so nothing is lost if the app closes on the way.
    private func picked(_ find: JSONValue) {
        guard let key = probe, let game = store.game, let planet = current(game) else { return }
        Haptics.success()
        probe = nil
        store.play(.send(probe: key, goal: planet.id, find: find, day: Day.key(Date()), at: (planet.finds.map { $0.at }.max() ?? 0) + 1))
    }

    private func demo() {
        guard Demo.isActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            switch Demo.name {
            case "planet-goal": editor = GoalRequest(kind: "planet")
            case "planet-edit": editor = store.game?.planets.first.map { GoalRequest(goal: $0.goal) }
            case "planet-step": card = store.game?.moons.first { $0.isOn }.map { GoalTarget(id: $0.id) }
            case "planet-rest": resting = true
            case "planet-level": showLevel = true
            case "planet-probe", "planet-found": nav.launching = true
            default: break
            }
        }
    }
}

/// Where a probe can go, while you're choosing.
private struct LandingSpots: View {
    let names: [String]
    @ObservedObject private var places = PlanetStage.shared.places

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(zip(names, places.at).enumerated()), id: \.offset) { i, spot in
                if let at = spot.1 {
                    LandingSpot(name: spot.0) { PlanetStage.shared.pick(i) }
                        .accessibilityIdentifier("landing-\(i)")
                        .offset(x: at.x - LandingSpot.width / 2, y: at.y - LandingSpot.ring / 2)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: places.at.isEmpty)
    }
}

/// A place where a probe can land: a glowing dot that calls for a tap, and what can be seen there from afar.
private struct LandingSpot: View {
    static let width: CGFloat = 132
    static let ring: CGFloat = 56
    let name: String
    let action: () -> Void
    @State private var calling = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button(action: action) {
            VStack(spacing: -4) {
                ZStack {
                    Circle()
                        .stroke(Theme.accent, lineWidth: 3)
                        .frame(width: 47, height: 47)
                        .scaleEffect(calling ? 1.5 : 0.7)
                        .opacity(calling ? 0 : 0.9)
                        .animation(still ? nil : .easeOut(duration: 1.7).repeatForever(autoreverses: false), value: calling)
                    Circle().fill(Theme.accent).frame(width: 32, height: 32)
                        .shadow(color: Color(hex: 0xA797F5).opacity(0.7), radius: 11)
                    Circle().fill(Color.white).frame(width: 22, height: 22)
                }
                .frame(width: LandingSpot.ring, height: LandingSpot.ring)
                .contentShape(Circle())
                Text(name)
                    .font(.ui(14, .medium))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.elevated.opacity(0.95)).shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2))
            }
            .frame(width: LandingSpot.width)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityHint("Sends the probe there")
        .onAppear { calling = !still }
    }
}

/// Where the planet will be, when it takes a moment to draw.
private struct ComingIntoView: View {
    @State private var shown = false
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(spacing: 18) {
            Circle()
                .fill(RadialGradient(colors: [Theme.accent, Theme.accent.opacity(0)], center: UnitPoint(x: 0.36, y: 0.3), startRadius: 0, endRadius: 128))
                .frame(width: 150, height: 150)
                .opacity(glow ? 0.22 : 0.4)
                .scaleEffect(glow ? 1.05 : 1)
            Text("Coming into view…").font(.ui(14)).foregroundColor(Theme.secondaryText)
        }
        .opacity(shown ? 1 : 0)
        .task {
            // Most of the time it's there before this would be.
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.8)) { shown = true }
            guard !still else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { glow = true }
        }
        .allowsHitTesting(false)
    }
}

/// The Planet tab with the system's bar, which has room for four tabs and the brain dump: the planet is on one side,
/// streaks and milestones on the other.
@available(iOS 26.0, *)
struct PlanetTab: View {
    var onFocus: (PlanTask, Bool) -> Void
    var onRunSteps: (PlanTask, [Subtask]) -> Void
    @ObservedObject private var nav = Navigator.shared

    var body: some View {
        NavigationStack {
            ZStack {
                if nav.showsProgress {
                    JourneyView().transition(.opacity)
                } else {
                    PlanetView(onFocus: onFocus, onRunSteps: onRunSteps).transition(.opacity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { SkySwitch() } }
        }
    }
}

/// Turns the Planet tab over.
struct SkySwitch: View {
    @ObservedObject private var nav = Navigator.shared
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 0) {
            side(.planet) { PlanetGlyph(selected: !nav.showsProgress).scaleEffect(0.88) }
            side(.progress) { StatsGlyph(selected: nav.showsProgress).scaleEffect(0.84) }
        }
        .padding(4)
        .liquidGlass(in: Capsule())
    }

    private func side<Glyph: View>(_ tab: MainTab, @ViewBuilder _ glyph: () -> Glyph) -> some View {
        let on = nav.showsProgress == (tab == .progress)
        return Button {
            guard !on else { return }
            Haptics.selection()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { nav.tab = tab }
        } label: {
            glyph()
                .frame(width: 46, height: 36)
                .background {
                    if on { Capsule().fill(Theme.chipSelected).matchedGeometryEffect(id: "side", in: selection) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.spoken)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The goal page: a goal to change, or what a new one starts as.
struct GoalRequest: Identifiable {
    let id = UUID()
    var goal: GameGoal?
    var kind: String?
    var of: String?
}

/// A little probe: a rocket body with a round window and two wings.
struct ProbeGlyph: View {
    var size: CGFloat = 20

    var body: some View {
        Canvas { context, area in
            let s = area.width / 24
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            var body = Path()
            body.move(to: p(12, 3))
            body.addCurve(to: p(15.8, 11), control1: p(14.6, 5), control2: p(15.8, 8))
            body.addCurve(to: p(14.5, 16.2), control1: p(15.8, 13), control2: p(15.3, 14.8))
            body.addLine(to: p(9.5, 16.2))
            body.addCurve(to: p(8.2, 11), control1: p(8.7, 14.8), control2: p(8.2, 13))
            body.addCurve(to: p(12, 3), control1: p(8.2, 8), control2: p(9.4, 5))
            var wings = Path()
            wings.move(to: p(8.6, 12.5))
            wings.addLine(to: p(5.4, 15.2))
            wings.addLine(to: p(5.4, 18.8))
            wings.addLine(to: p(8.9, 17))
            wings.move(to: p(15.4, 12.5))
            wings.addLine(to: p(18.6, 15.2))
            wings.addLine(to: p(18.6, 18.8))
            wings.addLine(to: p(15.1, 17))
            wings.move(to: p(12, 19))
            wings.addLine(to: p(12, 21.4))
            let line = StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round)
            context.stroke(body, with: .foreground, style: line)
            context.stroke(wings, with: .foreground, style: line)
            context.stroke(Path(ellipseIn: CGRect(x: 10.4 * s, y: 8 * s, width: 3.2 * s, height: 3.2 * s)), with: .foreground, style: line)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
