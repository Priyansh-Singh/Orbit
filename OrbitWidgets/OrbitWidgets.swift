import ActivityKit
import SwiftUI
import WidgetKit

@main
struct OrbitWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextWidget()
        TodayWidget()
        StreakWidget()
        FocusLiveActivity()
    }
}

/// Reads the copy of the plan that Orbit left, and says when to look again: whenever a task begins or is over, and at midnight.
struct PlanProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlanWidgetEntry { PlanWidgetEntry(date: Date(), plan: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (PlanWidgetEntry) -> Void) {
        let plan = Self.plan()
        // The widget gallery shows a day that looks like something.
        completion(PlanWidgetEntry(date: Date(), plan: plan ?? (context.isPreview ? .sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlanWidgetEntry>) -> Void) {
        let now = Date(), plan = Self.plan()
        let midnight = Calendar.current.startOfDay(for: now)
        let first = PlanWidgetEntry(date: now, plan: plan)
        var entries = [first]
        for minute in PlanMoment.changes(in: plan?.items(on: first.day) ?? [], after: first.minute).prefix(40) {
            if let date = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: midnight), date > now {
                entries.append(PlanWidgetEntry(date: date, plan: plan))
            }
        }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: midnight) ?? now.addingTimeInterval(3600)
        entries.append(PlanWidgetEntry(date: tomorrow, plan: plan))
        completion(Timeline(entries: entries, policy: .after(tomorrow.addingTimeInterval(60))))
    }

    private static func plan() -> PlanSnapshot? { SharedBox.plan()?.applying(SharedBox.taps()) }
}

extension PlanSnapshot {
    /// For the widget gallery.
    static var sample: PlanSnapshot {
        let key = PlanWidgetEntry(date: Date(), plan: nil).day
        return PlanSnapshot(days: [Day(key: key, items: [
            Item(id: "1", title: "Breakfast", emoji: "🍳", color: 0xF3EED3, start: 480, minutes: 20, status: "done"),
            Item(id: "2", title: "Write the report", emoji: "📝", color: 0x9A8CF2, start: 600, minutes: 45),
            Item(id: "3", title: "Lunch and a walk", emoji: "🥗", color: 0xEDF5A9, start: 780, minutes: 40),
            Item(id: "4", title: "Call the dentist", emoji: "🦷", color: 0xA8D8CD, minutes: 10),
            Item(id: "5", title: "Tidy for ten minutes", emoji: "🧺", color: 0xF2C5A6, start: 1110, minutes: 10),
        ])], streak: 12, milestone: 7, theme: "dark")
    }
}

extension View {
    /// iOS 17 draws the background itself, and leaves it out where it doesn't belong.
    @ViewBuilder func widgetBackdrop<Backdrop: View>(@ViewBuilder _ backdrop: () -> Backdrop) -> some View {
        let back = backdrop()
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { back }
        } else {
            padding(16).background(back)
        }
    }
}

struct NextWidget: Widget {
    struct Content: View {
        @Environment(\.widgetFamily) private var family
        @Environment(\.colorScheme) private var scheme
        let entry: PlanWidgetEntry

        var body: some View {
            let look = WidgetLook(theme: entry.plan?.theme ?? "dark", system: scheme)
            let view = NextWidgetView(entry: entry, family: family, look: look)
            view
                .widgetURL(entry.plan == nil ? OrbitLink.today.url : view.link.url)
                .widgetBackdrop { PlanBackdrop(look: look) }
        }
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.orbit.next", provider: PlanProvider()) { Content(entry: $0) }
            .configurationDisplayName("Up next")
            .description("The one thing to do now.")
            .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct TodayWidget: Widget {
    struct Content: View {
        @Environment(\.widgetFamily) private var family
        @Environment(\.colorScheme) private var scheme
        let entry: PlanWidgetEntry

        var body: some View {
            let look = WidgetLook(theme: entry.plan?.theme ?? "dark", system: scheme)
            TodayWidgetView(entry: entry, family: family, look: look)
                .widgetURL((entry.plan != nil && entry.moment.items.isEmpty ? OrbitLink.add : .today).url)
                .widgetBackdrop { PlanBackdrop(look: look) }
        }
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.orbit.today", provider: PlanProvider()) { Content(entry: $0) }
            .configurationDisplayName("Today")
            .description("What's left today. Tick things off right here.")
            .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct StreakWidget: Widget {
    struct Content: View {
        @Environment(\.widgetFamily) private var family
        let entry: PlanWidgetEntry

        var body: some View {
            StreakWidgetView(entry: entry, family: family)
                .widgetURL(OrbitLink.progress.url)
                .widgetBackdrop { StreakBackdrop(plan: entry.plan) }
        }
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.orbit.streak", provider: PlanProvider()) { Content(entry: $0) }
            .configurationDisplayName("Streak")
            .description("Your streak, in front of your latest milestone.")
            .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusAttributes.self) { context in
            FocusBanner(state: context.state, isOver: context.isStale)
                .widgetURL(OrbitLink.focus.url)
                .activityBackgroundTint(WidgetLook.hex(0x15121F).opacity(0.92))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let over = state.finished || context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(state.emoji)
                        .font(.system(size: 22))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(WidgetLook.hex(state.color)))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FocusClock(state: state, over: over)
                        .font(.system(size: 24, weight: .semibold).monospacedDigit())
                        .frame(maxWidth: 90, maxHeight: .infinity, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        if let step = state.step { Text(step).font(.system(size: 12.5)).opacity(0.7).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        FocusBar(state: state, over: over)
                        if !over { FocusButtons(paused: state.pausedLeft != nil) }
                    }
                }
            } compactLeading: {
                Text(state.emoji)
            } compactTrailing: {
                FocusClock(state: state, over: over)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .frame(maxWidth: 44)
            } minimal: {
                Text(state.emoji)
            }
            .widgetURL(OrbitLink.focus.url)
            .keylineTint(WidgetLook.hex(0x9D8CF5))
        }
    }
}
