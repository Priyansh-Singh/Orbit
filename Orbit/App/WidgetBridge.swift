import ActivityKit
import Foundation
import WidgetKit

/// Where the app should go next, when a widget, the Lock Screen or Siri opened it.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var link: OrbitLink?
}

/// Keeps the widgets' copy of the plan up to date, and does for real what was ticked off in them.
@MainActor
enum WidgetBridge {
    private static var last: PlanSnapshot?
    private static var waiting = false

    static func snapshot(of store: AppStore, days: Int, now: Date = Date()) -> PlanSnapshot {
        let all = (0..<days).map { offset -> PlanSnapshot.Day in
            let date = Day.add(offset, to: now)
            let events = PhoneCalendars.shared.events(on: date)
            let items = TimeOfDay.allCases.flatMap { tod in
                PlanEntry.mix(store.tasks(on: date, in: tod), events.filter { $0.timeOfDay == tod })
            }
            return PlanSnapshot.Day(key: Day.key(date), items: items.map { entry in
                switch entry {
                case .task(let t):
                    return PlanSnapshot.Item(id: t.id.uuidString, title: t.title, emoji: t.emoji, color: TaskColor.rgb(t.color), start: t.startMinute,
                                             minutes: t.minutes, status: store.status(of: t, on: date)?.rawValue)
                case .event(let e):
                    return PlanSnapshot.Item(id: e.id, title: e.event.title, emoji: "", color: e.event.color, start: e.allDay ? nil : e.startMinute,
                                             minutes: e.minutes, isEvent: true)
                }
            })
        }
        return PlanSnapshot(days: all,
                            streak: store.currentStreak,
                            milestone: Milestone.reached(store.data.unlockedMilestones)?.days ?? 0,
                            theme: store.settings.theme)
    }

    static func publish(_ store: AppStore) {
        guard !Demo.isActive else { return }
        let snapshot = snapshot(of: store, days: SharedBox.isRoomy ? 7 : 2)
        guard snapshot != last else { return }
        last = snapshot
        SharedBox.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// After a change, once things have settled for a moment.
    nonisolated static func publishSoon() {
        Task { @MainActor in
            guard !Demo.isActive, !waiting else { return }
            waiting = true
            try? await Task.sleep(nanoseconds: 600_000_000)
            waiting = false
            publish(.live)
        }
    }

    /// Ticks off what was ticked off in a widget.
    static func collect(into store: AppStore) {
        guard !Demo.isActive else { return }
        let taps = SharedBox.taps()
        for tap in taps {
            guard let task = UUID(uuidString: tap.id).flatMap({ store.task(withId: $0) }), let day = Day.date(fromKey: tap.day),
                  (store.status(of: task, on: day) == .done) != tap.done else { continue }
            store.toggleDone(task, on: day)
        }
        // First the new plan, then away with the notes: the widgets add the two up.
        publish(store)
        if !taps.isEmpty { SharedBox.clear(.taps) }
    }
}

/// Shows the focus timer on the Lock Screen and in the Dynamic Island.
@MainActor
enum FocusLive {
    private static var wanted: FocusAttributes.ContentState?
    private static var isNew = false
    private static var work: Task<Void, Never>?

    /// Nothing takes it away. Only the newest state counts.
    nonisolated static func show(_ state: FocusAttributes.ContentState?) {
        // The timer lives on the main thread, though its type doesn't say so.
        if Thread.isMainThread { MainActor.assumeIsolated { want(state) } } else { Task { @MainActor in want(state) } }
    }

    private static func want(_ state: FocusAttributes.ContentState?) {
        guard !Demo.isActive else { return }
        wanted = state
        isNew = true
        guard work == nil else { return }
        work = Task {
            while isNew {
                isNew = false
                await update(wanted)
            }
            work = nil
        }
    }

    /// Waits until the Lock Screen shows the newest state.
    static func settle() async { await work?.value }

    private static func update(_ state: FocusAttributes.ContentState?) async {
        let running = Activity<FocusAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let state = state else {
            for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        if state.finished {
            for activity in running {
                await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(300)))
            }
            return
        }
        // Past its end it says so by itself, also when Orbit isn't running.
        let content = ActivityContent(state: state, staleDate: state.pausedLeft == nil ? state.end : nil)
        if let activity = running.first {
            await activity.update(content)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: FocusAttributes(), content: content, pushType: nil)
        }
    }
}
