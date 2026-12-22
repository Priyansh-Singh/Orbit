import Foundation

// What the widgets know. The app writes this small copy of the plan each time something changes;
// the widgets only read it, and leave a note when something is ticked off.

struct PlanSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var emoji: String
        /// 0xRRGGBB
        var color: Int
        var start: Int?
        var minutes: Int
        /// "done" or "skipped"
        var status: String?
        /// From a calendar: it's shown, but there's nothing to tick off.
        var isEvent: Bool?

        var isOpen: Bool { status == nil && isEvent != true }
    }

    struct Day: Codable, Equatable {
        var key: String
        var items: [Item]
    }

    /// Today and the days after it, each in the order of the day view.
    var days: [Day]
    var streak: Int
    /// The furthest milestone reached, by its number of days. 0 before the first.
    var milestone: Int
    /// "dark", "light" or "system", as in Settings.
    var theme: String

    func items(on key: String) -> [Item] { days.first { $0.key == key }?.items ?? [] }

    /// With what was ticked off in a widget since.
    func applying(_ taps: [WidgetTap]) -> PlanSnapshot {
        var copy = self
        for tap in taps {
            guard let d = copy.days.firstIndex(where: { $0.key == tap.day }),
                  let i = copy.days[d].items.firstIndex(where: { $0.id == tap.id }) else { continue }
            copy.days[d].items[i].status = tap.done ? "done" : nil
        }
        return copy
    }
}

/// Something ticked off, or not after all, in a widget. The app does it for real the next time it runs.
struct WidgetTap: Codable, Equatable {
    var id: String
    var day: String
    var done: Bool
}

/// The plan as a widget shows it at one moment.
struct PlanMoment: Equatable {
    var items: [PlanSnapshot.Item]
    var minute: Int

    var tasks: [PlanSnapshot.Item] { items.filter { $0.isEvent != true } }
    var finished: Int { tasks.filter { !$0.isOpen }.count }
    var total: Int { tasks.count }
    var fraction: Double { total == 0 ? 0 : Double(finished) / Double(total) }
    var isWrapped: Bool { total > 0 && finished == total }

    /// What's on now or comes next: something timed that isn't over, or else the first thing that's open.
    var next: PlanSnapshot.Item? {
        tasks.first { $0.isOpen && $0.start != nil && $0.start! + $0.minutes >= minute } ?? tasks.first { $0.isOpen }
    }

    /// Rows for a list: what's still open and the events that aren't over, starting with what's on now or next.
    /// If there's room left, what's done follows.
    func rows(_ count: Int) -> [PlanSnapshot.Item] {
        let open = items.filter { item in
            guard item.isEvent == true else { return item.isOpen }
            return item.start.map { $0 + item.minutes > minute } ?? true
        }
        // Untimed things have no moment of their own, so they come after today's remaining times. All-day events come first.
        func rank(_ item: PlanSnapshot.Item) -> (Int, Int) {
            guard let start = item.start else { return (item.isEvent == true ? 0 : 2, 0) }
            return start + item.minutes >= minute ? (1, start) : (3, start)
        }
        let sorted = open.enumerated().sorted { a, b in
            let (x, y) = (rank(a.element), rank(b.element))
            return (x.0, x.1, a.offset) < (y.0, y.1, b.offset)
        }.map { $0.element }
        return Array((sorted + tasks.filter { !$0.isOpen }).prefix(count))
    }

    /// When a widget has something new to show today: a task begins or is over.
    static func changes(in items: [PlanSnapshot.Item], after minute: Int) -> [Int] {
        let times = items.flatMap { item in item.start.map { [$0, $0 + item.minutes + 1] } ?? [] }
        return Array(Set(times.filter { $0 > minute && $0 < 1440 })).sorted()
    }
}

/// Where a tap on a widget or a notification leads.
enum OrbitLink: Equatable {
    case today
    case task(id: String, day: String)
    case focus
    case add
    case brainDump
    case progress

    static let scheme = "orbitplanner"

    var url: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        switch self {
        case .today: c.host = "today"
        case .task(let id, let day):
            c.host = "task"
            c.queryItems = [URLQueryItem(name: "id", value: id), URLQueryItem(name: "day", value: day)]
        case .focus: c.host = "focus"
        case .add: c.host = "add"
        case .brainDump: c.host = "braindump"
        case .progress: c.host = "progress"
        }
        return c.url ?? URL(string: Self.scheme + "://today")!
    }

    init?(_ url: URL) {
        guard url.scheme == Self.scheme, let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        func value(_ name: String) -> String { c.queryItems?.first { $0.name == name }?.value ?? "" }
        switch c.host {
        case "today": self = .today
        case "task": self = .task(id: value("id"), day: value("day"))
        case "focus": self = .focus
        case "add": self = .add
        case "braindump": self = .brainDump
        case "progress": self = .progress
        default: return nil
        }
    }
}
