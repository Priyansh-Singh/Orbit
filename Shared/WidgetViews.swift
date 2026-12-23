import AppIntents
import SwiftUI
import WidgetKit

// What the widgets look like. The app draws them too, in Settings › Widgets and Siri.

/// Their colours: dark like Orbit, or light if that's chosen in Settings.
struct WidgetLook {
    let light: Bool

    init(theme: String, system: ColorScheme) { light = theme == "light" || (theme == "auto" && system == .light) }

    var background: Color { light ? Self.hex(0xFCFCFC) : Self.hex(0x0E0D14) }
    var top: Color { light ? Self.hex(0xECE5FD) : Self.hex(0x241B3D) }
    var text: Color { light ? Self.hex(0x131215) : .white }
    var soft: Color { light ? Self.hex(0x6D6A73) : Self.hex(0xA6A3B0) }
    var faint: Color { light ? Self.hex(0xE4E1E6) : Self.hex(0x35323F) }
    var accent: Color { light ? Self.hex(0x6A53D8) : Self.hex(0x9D8CF5) }

    static func hex(_ rgb: Int) -> Color {
        Color(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, opacity: 1)
    }

    static func display(_ size: CGFloat) -> Font { .custom("OrbitSerifDisplay-Regular", fixedSize: size) }

    static func time(_ minute: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func length(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }
}

/// One moment of the plan, as a widget gets it.
struct PlanWidgetEntry: TimelineEntry {
    var date: Date
    /// Nothing until Orbit has shared a plan.
    var plan: PlanSnapshot?

    var day: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    var minute: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    var moment: PlanMoment { PlanMoment(items: plan?.items(on: day) ?? [], minute: minute) }
}

/// Ticks a task off from the Home Screen. Orbit does the rest the next time it runs.
struct ToggleTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Finish a task"
    static let isDiscoverable = false

    @Parameter(title: "Task") var id: String
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Done") var done: Bool

    init() {}
    init(id: String, day: String, done: Bool) {
        self.id = id
        self.day = day
        self.done = done
    }

    func perform() async throws -> some IntentResult {
        SharedBox.add(WidgetTap(id: id, day: day, done: done))
        return .result()
    }
}

// MARK: - Pieces

private struct Badge: View {
    let item: PlanSnapshot.Item
    var size: CGFloat = 26

    var body: some View {
        if item.isEvent == true {
            Capsule().fill(WidgetLook.hex(item.color)).frame(width: 4, height: size * 0.86).frame(width: size)
        } else {
            Text(item.emoji)
                .font(.system(size: size * 0.52))
                .frame(width: size, height: size)
                .background(Circle().fill(WidgetLook.hex(item.color)))
        }
    }
}

private struct Tick: View {
    let done: Bool
    let look: WidgetLook
    var size: CGFloat = 19

    var body: some View {
        ZStack {
            if done {
                Circle().fill(look.accent)
                Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .heavy)).foregroundColor(look.light ? .white : .black)
            } else {
                Circle().stroke(look.soft, lineWidth: 1.6)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Said when there's no plan to show: Orbit hasn't been opened yet, or this copy can't share with its widgets.
private struct NoPlan: View {
    let look: WidgetLook

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Open Orbit once")
                .font(WidgetLook.display(18))
                .foregroundColor(look.text)
            Text("Then your plan shows here. If it doesn't, sign Orbit with an app group.")
                .font(.system(size: 11.5))
                .foregroundColor(look.soft)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Up next

struct NextWidgetView: View {
    let entry: PlanWidgetEntry
    let family: WidgetFamily
    let look: WidgetLook

    private var next: PlanSnapshot.Item? { entry.moment.next }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let next = next {
                Text("\(next.start.map { WidgetLook.time($0) + " " } ?? "")\(next.title)")
            } else {
                Text(entry.moment.isWrapped ? "All wrapped up" : "Nothing planned")
            }
        case .accessoryCircular:
            Gauge(value: entry.moment.fraction) {
                Text("Orbit")
            } currentValueLabel: {
                Text(next?.emoji ?? "✓")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(next == nil ? "Orbit" : "Up next")
                        .font(.system(size: 12, weight: .semibold))
                        .opacity(0.7)
                    Text(next?.title ?? (entry.moment.isWrapped ? "All wrapped up" : "Nothing planned"))
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    if let next = next {
                        Text(line(next))
                            .font(.system(size: 13))
                            .opacity(0.8)
                    }
                }
                Spacer(minLength: 0)
            }
        default: small
        }
    }

    private func line(_ item: PlanSnapshot.Item) -> String {
        [item.start.map { WidgetLook.time($0) }, WidgetLook.length(item.minutes)].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private var small: some View {
        if entry.plan == nil {
            NoPlan(look: look)
        } else if let next = next {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Badge(item: next, size: 42)
                    Spacer(minLength: 0)
                    ring
                }
                Spacer(minLength: 6)
                Text(next.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(look.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text(line(next))
                    .font(.system(size: 12.5))
                    .foregroundColor(look.soft)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    ring
                }
                Spacer(minLength: 6)
                Text(entry.moment.isWrapped ? "All wrapped up" : "Nothing planned")
                    .font(WidgetLook.display(22))
                    .foregroundColor(look.text)
                    .minimumScaleFactor(0.8)
                Text(entry.moment.isWrapped ? "Enjoy the rest of your day." : "Tap to add something small.")
                    .font(.system(size: 12.5))
                    .foregroundColor(look.soft)
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(look.faint, lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(entry.moment.fraction))
                .stroke(look.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(entry.moment.finished)/\(entry.moment.total)")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(look.soft)
                .minimumScaleFactor(0.6)
        }
        .frame(width: 34, height: 34)
    }

    /// Where a tap goes.
    var link: OrbitLink { next.map { .task(id: $0.id, day: entry.day) } ?? .add }
}

// MARK: - Today

struct TodayWidgetView: View {
    let entry: PlanWidgetEntry
    let family: WidgetFamily
    let look: WidgetLook

    private var count: Int { family == .systemLarge ? 8 : 3 }

    var body: some View {
        if entry.plan == nil {
            NoPlan(look: look)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.date.formatted(.dateTime.weekday(.wide)))
                        .font(WidgetLook.display(20))
                        .foregroundColor(look.text)
                    Text(entry.date.formatted(.dateTime.day().month(.abbreviated)))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(look.soft)
                    Spacer(minLength: 0)
                    Text(entry.moment.isWrapped ? "All done ✨" : "\(entry.moment.finished) of \(entry.moment.total)")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(look.soft)
                }
                let rows = entry.moment.rows(count)
                if rows.isEmpty {
                    Spacer(minLength: 0)
                    Text("Nothing planned. Tap to add something small.")
                        .font(.system(size: 14))
                        .foregroundColor(look.soft)
                    Spacer(minLength: 0)
                } else {
                    VStack(spacing: 0) {
                        ForEach(rows) { row($0) }
                    }
                    .padding(.top, 5)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func row(_ item: PlanSnapshot.Item) -> some View {
        let open = item.isEvent == true || item.isOpen
        return HStack(spacing: 9) {
            Link(destination: (item.isEvent == true ? OrbitLink.today : .task(id: item.id, day: entry.day)).url) {
                HStack(spacing: 9) {
                    Badge(item: item, size: 25).opacity(open ? 1 : 0.5)
                    Text(item.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(open ? look.text : look.soft)
                        .strikethrough(!open)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.start.map { WidgetLook.time($0) } ?? (item.isEvent == true ? "All day" : WidgetLook.length(item.minutes)))
                        .font(.system(size: 12))
                        .foregroundColor(look.soft)
                }
            }
            if item.isEvent == true {
                Color.clear.frame(width: 30, height: 30)
            } else {
                tick(item)
            }
        }
        .frame(height: family == .systemLarge ? 36 : 31)
    }

    @ViewBuilder private func tick(_ item: PlanSnapshot.Item) -> some View {
        if #available(iOS 17.0, *), item.status != "skipped" {
            Button(intent: ToggleTaskIntent(id: item.id, day: entry.day, done: item.isOpen)) {
                Tick(done: !item.isOpen, look: look).frame(width: 30, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isOpen ? "Finish \(item.title)" : "Mark \(item.title) not done")
        } else {
            Tick(done: !item.isOpen, look: look).frame(width: 30, height: 30)
        }
    }
}

// MARK: - Streak

struct StreakWidgetView: View {
    let entry: PlanWidgetEntry
    let family: WidgetFamily

    static let milestones: [(days: Int, name: String)] = [(1, "Spark"), (3, "Ember"), (7, "Moonrise"), (14, "Comet"), (30, "Nebula"), (60, "Aurora"), (100, "Supernova"), (365, "Full Orbit")]

    private var streak: Int { entry.plan?.streak ?? 0 }

    /// The picture behind the number: the milestone reached, or Spark while it's still to come.
    static func art(_ plan: PlanSnapshot?) -> String {
        let name = milestones.last { $0.days <= (plan?.milestone ?? 0) }?.name ?? "Spark"
        return "preview-" + name.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    private var hint: String {
        guard let next = Self.milestones.first(where: { $0.days > streak }) else { return "Full Orbit" }
        let left = next.days - streak
        return "\(left) day\(left == 1 ? "" : "s") to \(next.name)"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: -1) {
                Image(systemName: "flame.fill").font(.system(size: 14))
                Text("\(streak)").font(.system(size: 20, weight: .bold)).minimumScaleFactor(0.6)
            }
        case .accessoryInline:
            Text("\(streak) day streak")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("\(streak) day streak").font(.system(size: 16, weight: .semibold))
                Text(hint).font(.system(size: 13)).opacity(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(streak)").font(WidgetLook.display(38))
                    Text(streak == 1 ? "day" : "days").font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                Text(hint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
            }
            .shadow(color: .black.opacity(0.7), radius: 5, x: 0, y: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// The milestone's own sky, darker at the bottom so the number stands out.
struct StreakBackdrop: View {
    let plan: PlanSnapshot?

    var body: some View {
        Image(StreakWidgetView.art(plan))
            .resizable()
            .aspectRatio(contentMode: .fill)
            .overlay { LinearGradient(colors: [Color.clear, Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom) }
    }
}

struct PlanBackdrop: View {
    let look: WidgetLook

    var body: some View {
        LinearGradient(colors: [look.top, look.background], startPoint: .top, endPoint: .center)
    }
}

// MARK: - The focus timer on the Lock Screen

struct FocusBanner: View {
    let state: FocusAttributes.ContentState
    /// The time is up, though the app hasn't had the chance to say so.
    let isOver: Bool

    private var over: Bool { state.finished || isOver }

    private var line: String {
        if over { return state.next.map { "Next: \($0)" } ?? "Nice work. Take a breath." }
        if let left = state.pausedLeft { return "Paused with \(max(1, Int((left / 60).rounded(.up)))) min left" }
        return state.step ?? "Focus time"
    }

    var body: some View {
        VStack(spacing: 11) {
            HStack(spacing: 12) {
                Text(state.emoji)
                    .font(.system(size: 22))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(WidgetLook.hex(state.color)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(over && state.next == nil ? "\(state.title) is done" : state.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(line)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                FocusClock(state: state, over: over)
                    .font(.system(size: 28, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white)
                    .frame(maxWidth: 104, alignment: .trailing)
            }
            HStack(spacing: 12) {
                FocusBar(state: state, over: over)
                if !over { FocusButtons(paused: state.pausedLeft != nil) }
            }
        }
        .padding(16)
    }
}

struct FocusClock: View {
    let state: FocusAttributes.ContentState
    let over: Bool

    var body: some View {
        if over {
            Image(systemName: "checkmark")
        } else if let left = state.pausedLeft {
            let seconds = Int(left.rounded(.up))
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
        } else {
            Text(timerInterval: state.start...max(state.start, state.end), countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct FocusBar: View {
    let state: FocusAttributes.ContentState
    let over: Bool

    var body: some View {
        Group {
            if over {
                ProgressView(value: 1)
            } else if let left = state.pausedLeft {
                // While it's paused the bar shows what's behind you, and stands still.
                let total = max(1, state.end.timeIntervalSince(state.start))
                ProgressView(value: min(1, max(0, 1 - left / total)))
            } else {
                ProgressView(timerInterval: state.start...max(state.start, state.end), countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            }
        }
        .progressViewStyle(.linear)
        .tint(WidgetLook.hex(0x9D8CF5))
    }
}

struct FocusButtons: View {
    let paused: Bool

    var body: some View {
        if #available(iOS 17.0, *) {
            HStack(spacing: 8) {
                button(paused ? .resume : .pause, paused ? "play.fill" : "pause.fill", paused ? "Go on" : "Pause")
                button(.minute, "plus", "One more minute")
                button(.stop, "stop.fill", "End it")
            }
        }
    }

    @available(iOS 17.0, *)
    private func button(_ action: FocusControlIntent.Action, _ symbol: String, _ label: String) -> some View {
        Button(intent: FocusControlIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 36, height: 30)
                .background(Capsule().fill(Color.white.opacity(0.16)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
