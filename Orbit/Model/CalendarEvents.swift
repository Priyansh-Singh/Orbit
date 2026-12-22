import Foundation

// Calendar events and Apple reminders, once they're out of EventKit: what falls on which day, and how one
// becomes a task. The Windows app has the first half too (src/model/calendar.ts), for published calendars.

struct CalendarEvent: Identifiable, Hashable {
    /// The same each time the calendar is read: the event and when this one starts.
    var id: String
    var title: String
    var place: String? = nil
    var allDay: Bool
    var start: Date
    var end: Date
    /// The calendar's own colour, as 0xRRGGBB, and its name.
    var color: Int = 0xCBC6D6
    var calendar: String = ""
}

/// One event as it falls on one day.
struct DayEvent: Identifiable, Hashable {
    var event: CalendarEvent
    var allDay: Bool
    var startMinute: Int
    var minutes: Int
    var timeOfDay: TimeOfDay

    var id: String { event.id }
    /// Where it sits among the day's tasks (Arrange.sortKey).
    var sortKey: Double { allDay ? -1 : Double(startMinute) }

    /// "All day" or "9:30 – 10:45 AM"
    var time: String {
        if allDay { return "All day" }
        let from = Day.timeString(startMinute)
        return minutes > 0 ? from + " – " + Day.timeString((startMinute + minutes) % 1440) : from
    }

    /// What's on `day`, all-day events first. An event that runs past midnight shows on each of its days.
    static func on(_ day: Date, from events: [CalendarEvent], calendar: Calendar = .current) -> [DayEvent] {
        let from = calendar.startOfDay(for: day)
        guard let to = calendar.date(byAdding: .day, value: 1, to: from) else { return [] }
        func minute(_ date: Date) -> Int {
            let c = calendar.dateComponents([.hour, .minute], from: date)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
        return events.compactMap { e -> DayEvent? in
            if e.start >= to || (e.end > e.start ? e.end <= from : e.start < from) { return nil }
            let whole = e.allDay || (e.start <= from && e.end >= to)
            let start = e.start <= from ? 0 : minute(e.start)
            let end = e.end >= to ? 1440 : minute(e.end)
            return DayEvent(event: e, allDay: whole, startMinute: start, minutes: max(0, end - start), timeOfDay: whole ? .anytime : .from(minute: start))
        }
        .sorted { ($0.sortKey, $0.event.start, $0.event.title) < ($1.sortKey, $1.event.start, $1.event.title) }
    }

    /// The event as a task of your own, so it can be ticked off, broken down or moved.
    func task(on day: Date) -> PlanTask {
        var task = PlanTask(title: event.title,
                            emoji: EmojiGuesser.emoji(for: event.title, fallback: "📅"),
                            color: TaskColor.custom + event.color,
                            minutes: allDay ? 30 : max(5, min(600, minutes == 0 ? 30 : minutes)),
                            timeOfDay: timeOfDay,
                            startMinute: allDay ? nil : startMinute,
                            date: Day.key(day),
                            startDate: Day.key(day))
        task.notes = event.place ?? ""
        return task
    }
}

/// A task or an event, in one list.
enum PlanEntry: Identifiable, Hashable {
    case task(PlanTask)
    case event(DayEvent)

    var id: String {
        switch self {
        case .task(let task): return task.id.uuidString
        case .event(let event): return event.id
        }
    }

    /// Both in order of time. The tasks keep the order they came in.
    static func mix(_ tasks: [PlanTask], _ events: [DayEvent]) -> [PlanEntry] {
        var out: [PlanEntry] = []
        var waiting = events[...]
        for task in tasks {
            while let next = waiting.first, next.sortKey <= Arrange.sortKey(task) {
                out.append(.event(next))
                waiting = waiting.dropFirst()
            }
            out.append(.task(task))
        }
        return out + waiting.map { .event($0) }
    }
}

/// Something from Apple's Reminders app.
struct PhoneReminder: Identifiable, Hashable {
    var id: String
    var title: String
    var notes: String = ""
    var list: String
    var due: DateComponents? = nil
    /// Apple's scale: 1 to 4 is high, 5 medium, 6 to 9 low, 0 none.
    var priority: Int = 0
    /// 1 = Sunday … 7 = Saturday, for one that repeats every day or on certain days each week.
    var repeatDays: [Int] = []

    /// With a day it goes into the plan; without one it goes onto a list.
    var isPlanned: Bool { due?.day != nil }

    var orbitPriority: Priority {
        switch priority {
        case 1...4: return .high
        case 5: return .medium
        case 6...9: return .low
        default: return Priority.none
        }
    }

    /// One that's overdue lands on today.
    func task(today: Date = Date(), calendar: Calendar = .current) -> PlanTask? {
        guard var due = due, due.day != nil else { return nil }
        due.timeZone = nil
        guard let when = calendar.date(from: DateComponents(year: due.year, month: due.month, day: due.day, hour: 12)) else { return nil }
        let day = Day.key(max(when, calendar.startOfDay(for: today)), calendar: calendar)
        let start = due.hour.map { $0 * 60 + (due.minute ?? 0) }
        var task = PlanTask(title: title,
                            emoji: EmojiGuesser.emoji(for: title),
                            color: title.count % Pastel.allCases.count,
                            minutes: EmojiGuesser.minutes(for: title),
                            timeOfDay: start.map { TimeOfDay.from(minute: $0) } ?? .anytime,
                            startMinute: start,
                            repeatDays: repeatDays,
                            date: repeatDays.isEmpty ? day : nil,
                            startDate: day)
        task.notes = notes
        return task
    }

    var item: TodoItem {
        var item = TodoItem(title: title, emoji: EmojiGuesser.emoji(for: title), priority: orbitPriority)
        if !notes.isEmpty { item.notes = notes }
        return item
    }
}
