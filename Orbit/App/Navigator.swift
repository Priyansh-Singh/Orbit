import SwiftUI
import UIKit

enum MainTab: String, CaseIterable, Hashable {
    case lists, day, focus, planet, progress
}

/// Where you are in the app. It lives outside the views, because the system's tab bar gives every tab a view tree of its own.
@MainActor
final class Navigator: ObservableObject {
    static let shared = Navigator()

    @Published var tab: MainTab = Demo.mainTab {
        didSet {
            guard tab.button == .planet else { return }
            if showsProgress != (tab == .progress) { showsProgress = tab == .progress }
            // Turning over closes the other side's Settings page.
            if let open = settings, open != tab, open.button == .planet { settings = nil }
        }
    }
    /// The system's bar has room for four tabs and the brain dump, so there Progress is the other side of the Planet tab.
    @Published private(set) var showsProgress = Demo.mainTab == .progress
    @Published var selectedDate = Date()
    @Published var showPlanner = Demo.name.hasPrefix("planner")
    /// The tab with Settings open on top of it.
    @Published var settings: MainTab?
    /// The planet in front on the Planet tab.
    @Published var planetId: String?
    /// A probe is about to leave: the Planet tab shows where it can land as soon as the planet is drawn.
    @Published var launching = false
    /// A goal to start on the Planet tab, as soon as it's open.
    @Published var newGoal: GoalRequest?
    /// A short line above the tab bar, like "Added to today". It goes away by itself.
    @Published var message: String?

    func say(_ text: String) { message = text }

    /// Goes to the Planet tab with a new goal's page open.
    func start(_ goal: GoalRequest) {
        settings = nil
        newGoal = goal
        go(.planet)
    }

    func go(_ tab: MainTab) {
        withAnimation(.easeInOut(duration: 0.25)) { self.tab = tab }
    }

    /// Goes to the top page of the day, for a link that opens something there.
    func goToDay(_ date: Date) {
        settings = nil
        selectedDate = date
        go(.day)
    }

    func settingsOpen(on tab: MainTab) -> Binding<Bool> {
        Binding(get: { self.settings == tab }, set: { on in
            if on { self.settings = tab } else if self.settings == tab { self.settings = nil }
        })
    }
}

/// iOS 26 has a real Liquid Glass tab bar and top buttons, which bend, stretch and merge as you touch them.
/// Orbit uses those on iPhones that have them. iPads and older iPhones keep Orbit's own bar.
@MainActor
enum NativeBar {
    static let isOn: Bool = {
        guard GlassSupport.isLiquid else { return false }
        return UIDevice.current.userInterfaceIdiom == .phone
    }()

    /// Empty room at the end of a screen. The system's bar makes its own.
    static func room(_ ownBar: CGFloat) -> CGFloat { isOn ? 28 : ownBar }
}

/// Settings opens as a page of its own where the top bar can go back, and as a sheet elsewhere.
struct SettingsDoor: ViewModifier {
    let tab: MainTab
    @ObservedObject private var nav = Navigator.shared
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var cloud: SyncEngine

    func body(content: Content) -> some View {
        if NativeBar.isOn {
            content.navigationDestination(isPresented: nav.settingsOpen(on: tab)) { SettingsView() }
        } else {
            content.sheet(isPresented: nav.settingsOpen(on: tab)) {
                SettingsView()
                    .environmentObject(store)
                    .environmentObject(cloud)
            }
        }
    }
}
