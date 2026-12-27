import SwiftUI
import UIKit

@main
struct OrbitApp: App {
    @StateObject private var store = AppStore.live
    @StateObject private var focus = FocusTimer.live
    @StateObject private var noise = NoisePlayer()
    @StateObject private var cloud = SyncEngine.live
    @StateObject private var look = Look.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationManager.shared.configure()
        UITextView.appearance().backgroundColor = .clear
        Look.shared.apply(AppStore.live.settings)
        // Set here and not in a view: iOS also starts the app without one, for a button on the Lock Screen.
        let store = AppStore.live, focus = FocusTimer.live
        focus.onFinished = { store.addFocus(minutes: $0, task: focus.taskId) }
        focus.onStepDone = { step, task, minutes in
            store.addFocus(minutes: minutes, task: task)
            guard let task = store.task(withId: task), let sub = task.subtasks.first(where: { $0.id == step }),
                  !store.isSubtaskDone(sub, of: task, on: Date()) else { return }
            store.toggleSubtask(sub, of: task, on: Date())
            Haptics.success()
        }
        FocusRemote.run = { action in
            switch action {
            case "pause": focus.pause()
            case "resume": focus.resume()
            case "minute": focus.addMinute()
            case "stop":
                let task = focus.taskId
                store.addFocus(minutes: focus.stop(), task: task)
            default: break
            }
            store.saveNow()
            await FocusLive.settle()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(focus)
                .environmentObject(noise)
                .environmentObject(cloud)
                .preferredColorScheme(look.scheme)
                .tint(Theme.hint)
                .onChange(of: store.settings) { look.apply($0) }
                .onOpenURL { Router.shared.link = OrbitLink($0) ?? Router.shared.link }
                .onAppear {
                    cloud.attach(store, restore: !Demo.isActive)
                    if Demo.name == "settings" || Demo.name == "day" { cloud.showDemoState() }
                    if Demo.name == "sync-selftest" {
                        Task { @MainActor in await SyncSelfTest.run() }
                    }
                }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                look.apply(store.settings)
                WidgetBridge.collect(into: store)
                store.refreshNotificationStatus()
                store.rescheduleNotifications()
                store.checkMilestones()
                // It may be another day by now.
                store.refreshGame()
                cloud.sync()
            case .background:
                store.settleGame()
                store.saveNow()
                WidgetBridge.publish(store)
                cloud.flush()
                if cloud.isOn { SyncEngine.scheduleBackgroundRefresh() }
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(SyncEngine.refreshTaskId)) {
            await WidgetBridge.collect(into: .live)
            await SyncEngine.runBackgroundRefresh()
            await WidgetBridge.publish(.live)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        // Before anything is drawn: a new font redraws the app below, which reads it right away.
        let _ = AppFont.use(store.settings.font)
        ZStack {
            Theme.background.ignoresSafeArea()
            if store.data.onboarded {
                MainView()
                    // Another font means drawing every word again.
                    .id(store.settings.font)
                    .transition(.opacity)
            } else {
                OnboardingFlow()
                    .environment(\.colorScheme, .dark)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: store.data.onboarded)
        .onChange(of: store.data.onboarded) { done in
            // After a reset, the app starts at today again.
            if !done { Navigator.shared.goToDay(Date()) }
        }
    }
}

// MARK: - Main shell with the tab bar

struct MainView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var focus: FocusTimer
    @EnvironmentObject var noise: NoisePlayer
    @Environment(\.scenePhase) private var scenePhase

    @EnvironmentObject var cloud: SyncEngine
    @ObservedObject private var nav = Navigator.shared
    @State private var toast: Milestone?
    @State private var newsOpen = false

    private var hasNews: Bool { store.game.map { NewsPage.hasNews($0, on: nav.tab) } ?? false }

    var body: some View {
        let _ = Demo.isActive ? print("TAB main body, tab: \(nav.tab)") : ()
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            if #available(iOS 26.0, *), NativeBar.isOn {
                NativeTabs(nav: nav, screen: page)
                    .ignoresSafeArea()
            } else {
                TabScreen(tab: nav.tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The bar sits 21pt above the screen edge, partly inside the home-indicator area,
                // the way iOS 26 tab bars do.
                BottomBar(tab: $nav.tab, onPlanner: { nav.showPlanner = true })
                    .padding(.horizontal, 20)
                    .padding(.bottom, 21)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            }
            BottomNote()
                .padding(.bottom, NativeBar.isOn ? 62 : 58)
                .zIndex(5)
            if newsOpen, let game = store.game, NewsPage.hasNews(game, on: nav.tab) {
                NewsPage(game: game)
                    .transition(.opacity)
                    .zIndex(8)
            }
            toastView
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .zIndex(10)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task(id: hasNews) {
            // The tick and its confetti first, then the news.
            if hasNews { try? await Task.sleep(nanoseconds: 900_000_000) }
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { newsOpen = hasNews }
        }
        .onChange(of: store.game?.unpriced) { _ in RoughPricing.shared.look(store) }
        .fullScreenCover(isPresented: $nav.showPlanner) {
            PlannerView(onAdded: { nav.goToDay(Date()) })
            .environmentObject(store)
            .environmentObject(focus)
            .environmentObject(noise)
        }
        .onAppear {
            if Demo.isActive { print("TOAST main view appeared, pending: \(store.pendingTrophy?.name ?? "none")") }
        }
        .task(id: store.pendingTrophy?.days) { await presentPendingTrophy() }
        .onReceive(Router.shared.$link) { follow($0) }
        .task {
            // Tasks that start their own timer.
            while !Task.isCancelled {
                if scenePhase == .active, AutoStart.check(store, focus) {
                    Haptics.medium()
                    nav.go(.focus)
                }
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
        .task {
            // Screenshot check that switching tabs redraws the main view.
            guard Demo.name == "tab-switch" else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            print("TAB switching to focus")
            nav.go(.focus)
        }
        .onChange(of: focus.finishCount) { _ in
            Haptics.success()
            nav.go(.focus)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in store.refreshGame() }
    }

    /// Opens what a widget, the Lock Screen or Siri asked for. The day view opens a task or the add bar itself.
    private func follow(_ link: OrbitLink?) {
        guard let link = link else { return }
        switch link {
        case .today, .add: nav.goToDay(Date())
        case .task(_, let day): nav.goToDay(Day.date(fromKey: day) ?? Date())
        case .focus: nav.go(.focus)
        case .progress: nav.go(.progress)
        case .brainDump: nav.showPlanner = true
        }
        switch link {
        case .task, .add: break
        // Not while the publisher is still telling everyone.
        default: DispatchQueue.main.async { Router.shared.link = nil }
        }
    }

    /// A tab for the system's bar, which shows it outside this view tree.
    private func page(_ tab: MainTab) -> AnyView {
        AnyView(TabScreen(tab: tab)
            .environmentObject(store)
            .environmentObject(focus)
            .environmentObject(noise)
            .environmentObject(cloud)
            .tint(Theme.hint))
    }

    @ViewBuilder private var toastView: some View {
        let _ = Demo.isActive ? print("TOAST layer built, toast: \(toast?.name ?? "none")") : ()
        if let milestone = toast {
            TrophyToast(milestone: milestone, streak: store.currentStreak)
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { withAnimation(.easeInOut) { toast = nil } }
        }
    }

    /// Shows a newly unlocked trophy. The pending trophy is only cleared once this view has actually
    /// shown it, so a view that goes away during the short delay can't swallow it.
    @MainActor
    private func presentPendingTrophy() async {
        guard store.pendingTrophy != nil else { return }
        try? await Task.sleep(nanoseconds: 600_000_000)
        guard !Task.isCancelled, let milestone = store.pendingTrophy else { return }
        store.pendingTrophy = nil
        if Demo.isActive { print("TOAST showing \(milestone.name)") }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { toast = milestone }
        guard Demo.name != "day-toast" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            if toast == milestone {
                withAnimation(.easeInOut(duration: 0.35)) { toast = nil }
            }
        }
    }
}

/// The screen of one tab.
struct TabScreen: View {
    let tab: MainTab
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var focus: FocusTimer
    @ObservedObject private var nav = Navigator.shared

    var body: some View {
        switch tab {
        case .lists:
            ListsView(onPlanner: { nav.showPlanner = true })
        case .day:
            DayView(selectedDate: $nav.selectedDate,
                    onPlanner: { nav.showPlanner = true },
                    onFocus: time,
                    onRunSteps: timeSteps,
                    onGoToTab: { nav.go($0) })
        case .focus:
            FocusView()
        case .planet:
            if #available(iOS 26.0, *), NativeBar.isOn {
                PlanetTab(onFocus: time, onRunSteps: timeSteps)
            } else {
                PlanetView(onFocus: time, onRunSteps: timeSteps)
            }
        case .progress:
            JourneyView()
        }
    }

    /// Points the timer at a task, and starts it if asked to.
    private func time(_ task: PlanTask, start: Bool) {
        let busy = focus.phase == .running || focus.phase == .paused
        // Starting another task ends the one that's running, and its minutes count.
        if start && busy && focus.taskId != task.id {
            let before = focus.taskId
            store.addFocus(minutes: focus.stop(), task: before)
        }
        focus.attach(task)
        if start && focus.phase == .paused { focus.resume() }
        if start && focus.phase != .running { focus.start() }
        nav.go(.focus)
    }

    private func timeSteps(_ task: PlanTask, _ steps: [Subtask]) {
        if focus.phase == .running || focus.phase == .paused {
            let before = focus.taskId
            store.addFocus(minutes: focus.stop(), task: before)
        }
        focus.startSteps(task, steps: steps)
        nav.go(.focus)
    }
}

/// Starts the timer of a task that's due, once a day. One that's already under way when Orbit opens gets the time it has left.
enum AutoStart {
    private static let key = "autoStarted"

    @MainActor
    static func check(_ store: AppStore, _ focus: FocusTimer, now: Date = Date()) -> Bool {
        // Something else has the timer: this one waits for it.
        guard !Demo.isActive, focus.phase == .idle || focus.phase == .finished else { return false }
        let today = Day.key(now), minute = Day.minuteOfDay(now)
        let done = (UserDefaults.standard.stringArray(forKey: key) ?? []).filter { $0.hasSuffix(today) }
        for task in store.tasks(on: now).sorted(by: PlanTask.ordering) {
            guard task.autoStart == true, let start = task.startMinute, start <= minute, minute < start + task.minutes,
                  store.status(of: task, on: now) == nil, !done.contains("\(task.id.uuidString)@\(today)") else { continue }
            UserDefaults.standard.set(done + ["\(task.id.uuidString)@\(today)"], forKey: key)
            focus.reset()
            focus.start(task, until: Day.date(now, minute: start).addingTimeInterval(TimeInterval(task.minutes * 60)))
            return true
        }
        return false
    }
}

struct BottomBar: View {
    @Binding var tab: MainTab
    var onPlanner: () -> Void

    @Namespace private var pillSpace

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                item(.lists) { TodoGlyph(selected: tab == .lists) }
                item(.day) { CalendarGlyph(day: Calendar.current.component(.day, from: Date()), selected: tab == .day) }
                item(.focus) { FocusGlyph(selected: tab == .focus) }
                item(.planet) { PlanetGlyph(selected: tab == .planet) }
                item(.progress) { StatsGlyph(selected: tab == .progress) }
            }
            .padding(4.5)
            .liquidGlass(in: Capsule())
            Button {
                Haptics.soft()
                onPlanner()
            } label: {
                PlannerOrbGlyph(size: 62)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Brain dump planner")
        }
    }

    private func item<Glyph: View>(_ t: MainTab, @ViewBuilder glyph: () -> Glyph) -> some View {
        Button {
            if tab != t {
                Haptics.selection()
                withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { tab = t }
            }
        } label: {
            glyph()
                .scaleEffect(tab == t ? 1.06 : 1)
                .frame(maxWidth: .infinity)
                .frame(height: 53)
                .background {
                    if tab == t {
                        Capsule()
                            .fill(Color(dark: 0x000000, light: 0xFFFFFF).opacity(0.55))
                            .matchedGeometryEffect(id: "selected-tab", in: pillSpace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.spoken)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}

struct TodoGlyph: View {
    let selected: Bool
    var body: some View {
        Image(systemName: selected ? "checkmark.square.fill" : "checkmark.square")
            .font(.system(size: 24, weight: .regular))
            .foregroundColor(selected ? Theme.ink : Theme.secondaryText)
    }
}

struct CalendarGlyph: View {
    let day: Int
    let selected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Theme.ink : Color.clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(selected ? Theme.ink : Theme.secondaryText, lineWidth: 2.2)
            VStack(spacing: 0) {
                Rectangle()
                    .fill(selected ? Theme.onInk : Theme.secondaryText)
                    .frame(height: 2)
                    .padding(.top, 6.5)
                Spacer()
            }
            Text("\(day)")
                .font(.ui(12, .bold))
                .foregroundColor(selected ? Theme.onInk : Theme.secondaryText)
                .offset(y: 3)
        }
        .frame(width: 27, height: 27)
    }
}

struct FocusGlyph: View {
    let selected: Bool
    var body: some View {
        ZStack {
            Circle().stroke(Theme.track, lineWidth: 4)
            Circle()
                .trim(from: 0, to: 0.62)
                .stroke(selected ? Theme.ink : Theme.secondaryText, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 25, height: 25)
    }
}

/// A planet with a ring around it, tilted a little.
struct PlanetGlyph: View {
    let selected: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = UIColor(selected ? Theme.ink : Theme.secondaryText).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .light ? .light : .dark))
        Canvas { context, size in
            context.withCGContext { PlanetGlyph.draw(in: $0, side: size.width, ink: ink.cgColor, filled: selected) }
        }
        .frame(width: 28, height: 28)
    }

    /// Drawn on a square of any size, for this bar and for the system's.
    static func draw(in context: CGContext, side: CGFloat, ink: CGColor, filled: Bool) {
        let s = side / 28, middle = CGPoint(x: side / 2, y: side / 2)
        let ball = CGRect(x: middle.x - 7.6 * s, y: middle.y - 7.6 * s, width: 15.2 * s, height: 15.2 * s)
        // The ring, from where it comes out behind the ball on the right, round the front, to where it goes back in on the left.
        let ring = CGMutablePath(), tilt = CGAffineTransform(translationX: middle.x, y: middle.y).rotated(by: -0.42).scaledBy(x: 1, y: 0.34)
        ring.addArc(center: .zero, radius: 13 * s, startAngle: -0.62, endAngle: .pi + 0.62, clockwise: false, transform: tilt)
        context.saveGState()
        context.setLineCap(.round)
        context.setStrokeColor(ink)
        context.setFillColor(ink)
        if filled {
            context.fillEllipse(in: ball)
            // A gap between the ball and its ring, so both can be told apart.
            context.setBlendMode(.clear)
            context.addPath(ring)
            context.setLineWidth(5.6 * s)
            context.strokePath()
            context.setBlendMode(.normal)
        } else {
            context.setLineWidth(2.2 * s)
            context.strokeEllipse(in: ball.insetBy(dx: 1.1 * s, dy: 1.1 * s))
            context.setBlendMode(.clear)
            context.addPath(ring)
            context.setLineWidth(5 * s)
            context.strokePath()
            context.setBlendMode(.normal)
        }
        context.addPath(ring)
        context.setLineWidth(2.2 * s)
        context.strokePath()
        context.restoreGState()
    }
}

struct StatsGlyph: View {
    let selected: Bool
    var body: some View {
        Image(systemName: selected ? "chart.bar.fill" : "chart.bar")
            .font(.system(size: 23, weight: .regular))
            .foregroundColor(selected ? Theme.ink : Theme.secondaryText)
    }
}

struct TrophyToast: View {
    let milestone: Milestone
    let streak: Int

    var body: some View {
        let _ = Demo.isActive ? print("TOAST body built") : ()
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Trophy unlocked!")
                    .font(AppFont.display(24))
                    .foregroundColor(.white)
                Text("Showing up \(streak) day\(streak == 1 ? "" : "s") in a row")
                    .font(.ui(14.5))
                    .foregroundColor(.white.opacity(0.9))
                Capsule()
                    .fill(Color.white)
                    .frame(height: 5)
                    .padding(.top, 12)
                    .padding(.trailing, 24)
            }
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                StreakIcon(icon: milestone.palette, size: 116, play: 1)
                    .frame(width: 88, height: 84)
                Text(milestone.name.uppercased())
                    .font(.ui(10.5, .semibold))
                    .tracking(1.4)
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x7A7681), Color(hex: 0x58508A)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.5), radius: 20, x: 0, y: 8)
        .onAppear {
            if Demo.isActive { print("TOAST visible") }
        }
    }
}
