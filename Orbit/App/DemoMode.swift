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
        default: return name.hasPrefix("progress") ? .progress : name.hasPrefix("planet") ? .planet : .day
        }
    }

    /// The screens that need someone with a few weeks of points, goals and planets behind them.
    static var hasGame: Bool { name.hasPrefix("planet") && name != "planet-first" || name.hasPrefix("news") || name.hasSuffix("-game") }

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
        if hasGame { addGame(to: &d, now: now) } else {
            // The first good day would cover the screen with its news.
            for level in 1...4 { d.game["seen/level/\(level)"] = .bool(true) }
        }
        return d
    }

    /// Five weeks of a made-up student: a degree with three big steps, a short film, a count of books and three evenings of study.
    private static func addGame(to d: inout AppData, now: Date) {
        let days = 36
        func key(_ offset: Int) -> String { Day.key(Day.add(offset, to: now)) }
        func goal(_ id: String, _ title: String, _ emoji: String, _ kind: String, _ more: [String: JSONValue]) {
            var fields = more
            fields["title"] = .string(title)
            fields["emoji"] = .string(emoji)
            fields["kind"] = .string(kind)
            d.game["goal/\(id)"] = .object(fields)
        }
        let start = key(-days)
        goal("degree", "Finish my degree", "🎓", "planet", ["measure": .string("finish"), "made": .string(start), "due": .string(key(120)), "word": .string("Finish my degree#d2")])
        goal("physics", "Pass physics", "⚛️", "moon", ["measure": .string("finish"), "made": .string(start), "of": .string("degree"), "share": .int(30), "due": .string(key(21))])
        goal("report", "Hand in the lab report", "🧪", "moon", ["measure": .string("finish"), "made": .string(start), "of": .string("degree"), "share": .int(25), "due": .string(key(12))])
        goal("thesis", "Write my thesis", "📚", "moon", ["measure": .string("finish"), "made": .string(start), "of": .string("degree"), "share": .int(45), "due": .string(key(118))])
        goal("film", "Write a short film", "🎬", "planet", ["measure": .string("finish"), "made": .string(key(-9)), "word": .string("Write a short film#7")])
        goal("evenings", "Study three evenings", "🌙", "comet", ["made": .string(key(0)), "target": .int(3)])
        goal("books", "Read 12 books", "📖", "moon", ["measure": .string("count"), "target": .int(12), "unit": .string("books"), "made": .string(key(-30))])
        for i in 0..<4 { d.game["tally/books/\(i)"] = .string(key(-28 + i * 7)) }

        let kinds: [(String, String, Int, String?)] = [("Study physics", "⚛️", 45, "physics"), ("Problem set", "✏️", 60, "physics"), ("Write the lab report", "🧪", 60, "report"), ("Exercise", "🏃", 30, nil),
                                                      ("Call the bank", "🏦", 10, nil), ("Cook dinner", "🍲", 40, nil), ("Read a research paper", "📄", 45, "thesis"), ("Write a scene", "🎬", 45, "film")]
        var seed = 7
        func random() -> Double {
            seed = seed * 48271 % 2147483647
            return Double(seed) / 2147483647
        }
        func add(_ kind: (String, String, Int, String?), on day: String, tod: TimeOfDay = .anytime) -> PlanTask {
            let task = PlanTask(title: kind.0, emoji: kind.1, color: kind.0.count % 10, minutes: kind.2, timeOfDay: tod, date: day, startDate: day)
            d.tasks.append(task)
            if let goal = kind.3 { d.game["link/\(task.id.uuidString)"] = .string(goal) }
            return task
        }
        for offset in -days ..< 0 {
            let day = key(offset), many = offset > -6 && offset < -3 ? 1 : 2 + (random() < 0.4 ? 1 : 0)
            var done = d.status[day] ?? [:]
            for _ in 0..<many {
                let task = add(kinds[Int(random() * Double(offset > -9 ? 8 : 7))], on: day)
                if random() < 0.82 { done[task.id.uuidString] = .done }
            }
            d.status[day] = done
        }
        let today = key(0)
        let physics = add(("Study physics", "⚛️", 45, "physics"), on: today, tod: .morning)
        let results = add(("Write the results section", "🧪", 60, "report"), on: today)
        let bank = add(("Call the bank", "🏦", 10, nil), on: today, tod: .afternoon)
        _ = add(("Recalibrate the telescope", "🔭", 40, nil), on: today)
        d.status[today, default: [:]][physics.id.uuidString] = .done
        func far(_ id: String, _ done: Int, _ why: String, _ more: [String: JSONValue] = [:]) {
            var fields = more
            fields["done"] = .int(done)
            fields["by"] = .string("claude")
            fields["why"] = .string(why)
            fields["day"] = .string(key(-1))
            d.game["far/\(id)"] = .object(fields)
        }
        far("physics", 80, "You solved the last two problem sets without help", ["left": .int(6), "from": .string(key(9)), "to": .string(key(16))])
        far("report", 60, "The intro and method are written, the results are the big part left", ["left": .int(7)])
        far("thesis", 8, "Four papers read, nothing written yet")
        far("film", 4, "Two scenes so far")
        d.game["note/\(key(-1))"] = .object(["kind": .string("usual"),
                                             "text": .string("Five of seven done, and the lab report got its first 40 minutes. The bank call slipped for the third day. Tomorrow, when you've finished breakfast, make that call before anything else."),
                                             "ideas": .array([
                                                .object(["id": .string("a"), "say": .string("Call the bank at 9:30, right after breakfast"), "change": .object(["task": .string(bank.id.uuidString), "day": .string(today), "start": .int(570)])]),
                                                .object(["id": .string("b"), "say": .string("Ten minutes on your thesis tonight"), "add": .object(["title": .string("Open the thesis and write one line"), "day": .string(today), "minutes": .int(10), "tod": .string("evening"), "goal": .string("thesis")])]),
                                             ])])
        d.game["bar/\(today)"] = .object(["p": .int(14), "why": .string("Two steady days, so a normal one"),
                                          "small": .object(["say": .string("Open the results section and write one line"), "task": .string(results.id.uuidString)]),
                                          "challenge": .object(["say": .string("Finish the results section before 4"), "p": .int(3), "task": .string(results.id.uuidString)])])
        // Live through the days one by one, so levels and stages have the dates they'd really have.
        let rules = GameRules(), all = d.status
        for offset in -days ... 0 {
            let date = Day.add(offset, to: now)
            d.status = all.filter { $0.key <= key(offset) }
            guard let answer = rules.runAndWait(GameInput(d, date: date), records: d.game, generation: offset + days) else { continue }
            for (id, value) in answer.changes { d.game[id] = value == .null ? nil : value }
        }
        d.status = all
        // Which news is still waiting depends on the screen.
        let news = rules.runAndWait(GameInput(d, date: now), records: d.game, generation: 1000)?.view.news ?? []
        let newest = news.last { $0.type == "level" }?.key
        for entry in news {
            let keep = name == "news-level" ? entry.key == newest : name == "planet-reveal" ? entry.type == "stage" && entry.n == 4 : false
            if !keep { d.game["seen/\(entry.key)"] = .bool(true) }
        }
        if name == "news-moon" {
            d.game["end/physics"] = .object(["how": .string("done"), "day": .string(today)])
        }
        if name == "planet" || name == "planet-more" || name == "planet-scroll" {
            // A few things that probes brought.
            let brought: [(kind: String, place: String, spot: [Double])] = [("tree", "flat", [0.35, 0.62, 0.7]), ("whales", "sea", [-0.3, -0.25, 0.92]), ("aurora", "sky", [0, 1, 0])]
            for (i, find) in brought.enumerated() {
                let record: [String: JSONValue] = ["k": .string(find.kind), "d": .array(find.spot.map { JSONValue.double($0) }), "s": .int(11 + i), "a": .int(0), "p": .string(find.place),
                                                   "g": .string("degree"), "day": .string(key(-20 + i * 6)), "at": .int(i + 1), "from": .string("Problem set")]
                d.game["probe/L\(i + 1)"] = .object(record)
            }
        }
    }
}
