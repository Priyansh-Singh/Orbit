import SwiftUI
import UIKit

@main
struct OrbitApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var focus = FocusTimer()
    @StateObject private var noise = NoisePlayer()
    @StateObject private var cloud = SyncEngine()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationManager.shared.configure()
        UITextView.appearance().backgroundColor = .clear
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(focus)
                .environmentObject(noise)
                .environmentObject(cloud)
                .preferredColorScheme(.dark)
                .tint(Theme.hint)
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
                store.refreshNotificationStatus()
                store.rescheduleNotifications()
                store.checkMilestones()
                cloud.sync()
            case .background:
                store.saveNow()
                cloud.flush()
            default:
                break
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if store.data.onboarded {
                MainView()
                    .transition(.opacity)
            } else {
                OnboardingFlow()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: store.data.onboarded)
    }
}

// MARK: - Main shell with floating tab bar

enum MainTab: Hashable {
    case lists, day, focus, progress
}

struct MainView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var focus: FocusTimer
    @EnvironmentObject var noise: NoisePlayer

    @State private var tab: MainTab = Demo.mainTab
    @State private var selectedDate = Date()
    @State private var showPlanner = Demo.name.hasPrefix("planner")
    @State private var toast: Milestone?

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            currentTab
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            BottomBar(tab: $tab, onPlanner: { showPlanner = true })
                .padding(.horizontal, 18)
                .padding(.bottom, 2)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay(alignment: .top) { toastView }
        .fullScreenCover(isPresented: $showPlanner) {
            PlannerView(onAdded: {
                selectedDate = Date()
                tab = .day
            })
            .environmentObject(store)
            .environmentObject(focus)
            .environmentObject(noise)
        }
        .onAppear { presentPendingTrophy() }
        .onChange(of: store.pendingTrophy) { _ in presentPendingTrophy() }
        .onChange(of: focus.finishCount) { _ in
            store.addFocus(minutes: focus.sessionMinutes)
            Haptics.success()
            withAnimation(.easeInOut(duration: 0.25)) { tab = .focus }
        }
    }

    @ViewBuilder private var currentTab: some View {
        switch tab {
        case .lists:
            ListsView(onPlanner: { showPlanner = true })
        case .day:
            DayView(selectedDate: $selectedDate,
                    onPlanner: { showPlanner = true },
                    onFocus: { task in
                        focus.attach(task)
                        withAnimation(.easeInOut(duration: 0.25)) { tab = .focus }
                    },
                    onGoToTab: { t in withAnimation(.easeInOut(duration: 0.25)) { tab = t } })
        case .focus:
            FocusView()
        case .progress:
            JourneyView()
        }
    }

    @ViewBuilder private var toastView: some View {
        if let milestone = toast {
            TrophyToast(milestone: milestone, streak: store.currentStreak)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { withAnimation(.easeInOut) { toast = nil } }
        }
    }

    private func presentPendingTrophy() {
        guard let milestone = store.pendingTrophy else { return }
        store.pendingTrophy = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { toast = milestone }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
                if toast == milestone {
                    withAnimation(.easeInOut(duration: 0.35)) { toast = nil }
                }
            }
        }
    }
}

struct BottomBar: View {
    @Binding var tab: MainTab
    var onPlanner: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                item(.lists, glyph: AnyView(TodoGlyph(selected: tab == .lists)))
                item(.day, glyph: AnyView(CalendarGlyph(day: Calendar.current.component(.day, from: Date()), selected: tab == .day)))
                item(.focus, glyph: AnyView(FocusGlyph(selected: tab == .focus)))
                item(.progress, glyph: AnyView(StatsGlyph(selected: tab == .progress)))
            }
            .padding(5)
            .background(Capsule().fill(Color(hex: 0x1D1D1F)))
            .overlay(Capsule().stroke(Color(hex: 0x2E2E30), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 4)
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

    private func item(_ t: MainTab, glyph: AnyView) -> some View {
        Button {
            if tab != t {
                Haptics.selection()
                withAnimation(.easeInOut(duration: 0.2)) { tab = t }
            }
        } label: {
            glyph
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Capsule().fill(tab == t ? Color(hex: 0x0A0A0B) : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct TodoGlyph: View {
    let selected: Bool
    var body: some View {
        Image(systemName: selected ? "checkmark.square.fill" : "checkmark.square")
            .font(.system(size: 25, weight: .regular))
            .foregroundColor(selected ? .white : Color(hex: 0x8E8E93))
    }
}

struct CalendarGlyph: View {
    let day: Int
    let selected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Color.white : Color.clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(selected ? Color.white : Color(hex: 0x8E8E93), lineWidth: 2.2)
            VStack(spacing: 0) {
                Rectangle()
                    .fill(selected ? Color.black.opacity(0.85) : Color(hex: 0x8E8E93))
                    .frame(height: 2)
                    .padding(.top, 6.5)
                Spacer()
            }
            Text("\(day)")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(selected ? .black : Color(hex: 0x8E8E93))
                .offset(y: 3)
        }
        .frame(width: 27, height: 27)
    }
}

struct FocusGlyph: View {
    let selected: Bool
    var body: some View {
        ZStack {
            Circle().stroke(Color(hex: 0x3A3A3C), lineWidth: 4)
            Circle()
                .trim(from: 0, to: 0.62)
                .stroke(selected ? Color.white : Color(hex: 0x8E8E93), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 25, height: 25)
    }
}

struct StatsGlyph: View {
    let selected: Bool
    var body: some View {
        Image(systemName: selected ? "chart.bar.fill" : "chart.bar")
            .font(.system(size: 23, weight: .regular))
            .foregroundColor(selected ? .white : Color(hex: 0x8E8E93))
    }
}

struct TrophyToast: View {
    let milestone: Milestone
    let streak: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Trophy unlocked!")
                    .font(AppFont.display(30))
                    .foregroundColor(.white)
                Text("Showing up \(streak) day\(streak == 1 ? "" : "s") in a row")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.9))
                Capsule()
                    .fill(Color.white)
                    .frame(height: 7)
                    .padding(.top, 14)
                    .padding(.trailing, 24)
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                OrbView(palette: OrbPalette.of(milestone.palette), size: 78, seed: milestone.days, glow: false)
                Text(milestone.name.uppercased())
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(1.6)
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .background(
            RoundedRectangle(cornerRadius: 40, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x7A7681), Color(hex: 0x58508A)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.5), radius: 20, x: 0, y: 8)
    }
}
