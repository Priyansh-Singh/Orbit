import UIKit

/// Screenshot mode. Launching with `-demoScreen <name>` opens that screen filled with sample data.
/// Normal launches never pass this flag, and demo data is never saved, so real data is untouched.
enum Demo {
    static let screen: String? = UserDefaults.standard.string(forKey: "demoScreen")
    static var isActive: Bool { screen != nil }
    static var name: String { screen ?? "" }

    static let morningPicks: Set<String> = ["m.wake", "m.teeth", "m.water", "m.meds", "m.shower", "m.breakfast", "m.plan"]
    static let afternoonPicks: Set<String> = ["a.lunch", "a.deep", "a.coffee", "a.water"]
    static let eveningPicks: Set<String> = ["e.dinner", "e.tidy", "e.read", "e.teeth", "e.bed"]

    static let brainDump = "call mom tomorrow at 5pm, laundry tonight, finish the report asap, gym at 6pm for 45 min, reply to Jess, maybe clean the garage someday"

    static var mainTab: MainTab {
        switch name {
        case "lists", "lists-add", "lists-item", "lists-done": return .lists
        case "focus", "focus-running", "focus-paused", "focus-plain", "focus-steps": return .focus
        default: return name.hasPrefix("progress") ? .progress : .day
        }
    }

    /// A handwritten list, for the photo screens.
    static func photo() -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 1, green: 0.98, blue: 0.9, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let ink: [NSAttributedString.Key: Any] = [.font: UIFont(name: "Noteworthy-Light", size: 84) ?? UIFont.systemFont(ofSize: 84), .foregroundColor: UIColor(red: 0.16, green: 0.2, blue: 0.42, alpha: 1)]
            for (i, line) in ["Find passport", "Pack for the trip", "Call mom at 5pm", "Clean garage"].enumerated() {
                NSAttributedString(string: "- " + line, attributes: ink).draw(at: CGPoint(x: 90, y: 150 + CGFloat(i) * 220))
            }
        }
    }

    /// "week" and "cal-week" open the week, "month" and "cal-month" the month.
    static var planMode: PlanMode { name.hasSuffix("week") ? .week : name.hasSuffix("month") ? .month : .day }

    static let calendars = [PhoneCalendars.Calendar(id: "1", title: "Family", account: "iCloud", color: 0x34C759),
                            PhoneCalendars.Calendar(id: "2", title: "University", account: "Google", color: 0x3F8CFF),
                            PhoneCalendars.Calendar(id: "3", title: "Work", account: "Outlook", color: 0xFF9F0A)]

    static func events() -> [CalendarEvent] {
        let today = Day.start(Date())
        func event(_ id: String, _ title: String, day: Int, _ from: Int, _ to: Int, _ color: Int, _ calendar: String, place: String? = nil, allDay: Bool = false) -> CalendarEvent {
            let date = Day.add(day, to: today)
            return CalendarEvent(id: id, title: title, place: place, allDay: allDay, start: Day.date(date, minute: from), end: Day.date(date, minute: to), color: color, calendar: calendar)
        }
        return [event("1", "Grandma's birthday", day: 0, 0, 1439, 0x34C759, "Family", allDay: true),
                event("2", "Physics lecture", day: 0, 570, 645, 0x3F8CFF, "University", place: "Hall B"),
                event("3", "Team call", day: 0, 900, 930, 0xFF9F0A, "Work"),
                event("4", "Physics lecture", day: 2, 570, 645, 0x3F8CFF, "University", place: "Hall B"),
                event("5", "Dinner with Jess", day: 1, 1140, 1260, 0x34C759, "Family", place: "Luigi's"),
                event("6", "Dentist", day: -1, 660, 690, 0x34C759, "Family"),
                event("7", "Deadline", day: 6, 0, 1439, 0xFF9F0A, "Work", allDay: true)]
    }

    static var reminders: [PhoneReminder] {
        let soon = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Day.date(Day.add(1, to: Date()), minute: 1080))
        return [PhoneReminder(id: "1", title: "Renew library books", list: "Reminders", due: soon, priority: 5),
                PhoneReminder(id: "2", title: "Take vitamins", list: "Reminders", due: soon, repeatDays: Array(1...7)),
                PhoneReminder(id: "3", title: "Oat milk", list: "Groceries"),
                PhoneReminder(id: "4", title: "Rice", notes: "The big bag", list: "Groceries")]
    }

    static func sampleData() -> AppData {
        var d = AppData()
        d.userName = "Sam"
        d.onboarded = !name.hasPrefix("onb-")
        let now = Date()
        let todayKey = Day.key(now)
        let firstDay = Day.key(Day.add(-6, to: now))

        let routineIds = Catalog.suggested(for: .morning) + Catalog.suggested(for: .afternoon) + Catalog.suggested(for: .evening)
        for id in routineIds {
            guard let item = Catalog.item(withId: id) else { continue }
            d.tasks.append(PlanTask(title: item.title,
                                    emoji: item.emoji,
                                    color: item.color,
                                    minutes: item.minutes,
                                    timeOfDay: item.tod,
                                    startMinute: item.start,
                                    repeatDays: [1, 2, 3, 4, 5, 6, 7],
                                    startDate: firstDay))
        }
        var dentist = PlanTask(title: "Call the dentist", emoji: "🦷", color: Pastel.mint.rawValue, minutes: 10,
                               timeOfDay: .anytime, date: todayKey, startDate: todayKey)
        dentist.subtasks = [Subtask(title: "Find the number"), Subtask(title: "Check my calendar"), Subtask(title: "Call and book")]
        d.tasks.append(dentist)
        d.tasks.append(PlanTask(title: "Pay rent", emoji: "💳", color: Pastel.cream.rawValue, minutes: 5,
                                timeOfDay: .anytime, date: todayKey, startDate: todayKey))

        // Newer details, shown on their own screens so the others keep their look.
        if ["day-left", "leftovers", "day-tags", "detail-tags", "editor-tags"].contains(name) {
            let last = d.tasks.count - 1
            d.tasks[last].tags = ["home", "money"]
            d.tasks[last].startMinute = 18 * 60
            d.tasks[last].timeOfDay = .evening
            d.tasks[last].autoStart = true
            d.tasks[last].subtasks = [Subtask(title: "Open the bank app", minutes: 1), Subtask(title: "Send it", minutes: 3)]
        }
        if ["day-left", "leftovers"].contains(name) {
            for (i, (title, emoji)) in [("Return the parcel", "📦"), ("Email the landlord", "✉️"), ("Fix the bike light", "🚲")].enumerated() {
                let key = Day.key(Day.add(-1 - i, to: now))
                d.tasks.append(PlanTask(title: title, emoji: emoji, color: i * 3, minutes: 10 + i * 10, timeOfDay: .anytime, date: key, startDate: key))
            }
        }

        var todayStatus: [String: TaskStatus] = [:]
        for task in d.tasks where task.timeOfDay == .morning {
            switch task.title {
            case "Wake up", "Brush teeth", "Drink water", "Take meds": todayStatus[task.id.uuidString] = .done
            case "Shower": todayStatus[task.id.uuidString] = .skipped
            default: break
            }
        }
        if name == "day-done", let rent = d.tasks.last { todayStatus[rent.id.uuidString] = .done }
        d.status[todayKey] = todayStatus
        d.subtaskDone[todayKey + "|" + dentist.id.uuidString] = [dentist.subtasks[0].id.uuidString]

        d.activeDays = (0...3).map { Day.key(Day.add(-$0, to: now)) }
        d.unlockedMilestones = [1, 3]
        // "progress-5": the first five milestones reached.
        if name.hasPrefix("progress-"), let n = Int(name.dropFirst(9)) { d.unlockedMilestones = Milestone.all.prefix(n).map { $0.days } }
        d.bestStreak = 4
        d.totalCompleted = 23
        d.focusMinutes = [todayKey: 45, Day.key(Day.add(-1, to: now)): 30, Day.key(Day.add(-2, to: now)): 25]
        let pastMoods = [3, 2, 4]
        for i in 1...3 {
            d.moods[Day.key(Day.add(-i, to: now))] = MoodEntry(mood: pastMoods[i - 1])
        }

        var todo = TodoList(name: "To-do", emoji: "✅", isDefault: true)
        todo.items = [
            TodoItem(title: "Book dentist", emoji: "🦷", priority: .high, minutes: 15, notes: "Ask about the Tuesday slot", subtasks: [Subtask(title: "Find the number"), Subtask(title: "Check my calendar")]),
            TodoItem(title: "Finish slides", emoji: "📊", priority: .high),
            TodoItem(title: "Reply to Jess", emoji: "💬", priority: .medium),
            TodoItem(title: "Renew passport", emoji: "🛂", priority: .low),
            TodoItem(title: "Water the plants", emoji: "🪴", priority: .none, done: true, doneAt: now),
            TodoItem(title: "Back up phone", emoji: "📱", priority: .none),
        ]
        if name == "lists-done" {
            todo.items = [
                TodoItem(title: "Book dentist", emoji: "🦷", priority: .high),
                TodoItem(title: "Water the plants", emoji: "🪴", done: true, doneAt: now),
                TodoItem(title: "Finish slides", emoji: "📊", priority: .high, done: true, doneAt: now.addingTimeInterval(-60)),
                TodoItem(title: "Reply to Jess", emoji: "💬", priority: .medium, done: true, doneAt: Day.add(-1, to: now)),
                TodoItem(title: "Renew passport", emoji: "🛂", priority: .low, done: true, doneAt: Day.add(-3, to: now)),
            ]
        }
        var groceries = TodoList(name: "Groceries", emoji: "🛒", templateId: "groceries")
        groceries.items = [
            TodoItem(title: "Oat milk", emoji: "🥛"),
            TodoItem(title: "Bananas", emoji: "🍌"),
            TodoItem(title: "Coffee", emoji: "☕", priority: .high),
        ]
        let cleaning = TodoList(name: "Cleaning", emoji: "🧹", templateId: "cleaning")
        d.lists = [todo, groceries, cleaning]
        d.settings.notifications = false
        d.settings.theme = UserDefaults.standard.string(forKey: "demoTheme") ?? "dark"
        d.settings.font = UserDefaults.standard.string(forKey: "demoFont") ?? "orbit"
        if name == "day-routine" { d.settings.openRoutines = "morning" }
        if name == "day-flat" { d.settings.groupRoutines = false }
        return d
    }
}
