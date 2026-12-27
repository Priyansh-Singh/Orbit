import Foundation

// MARK: - Time of day

enum TimeOfDay: String, Codable, CaseIterable, Identifiable {
    case anytime, morning, afternoon, evening

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anytime: return "Anytime"
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        }
    }

    var icon: String {
        switch self {
        case .anytime: return "clock"
        case .morning: return "sunrise"
        case .afternoon: return "sun.max"
        case .evening: return "moon.stars"
        }
    }

    var placeholder: String {
        switch self {
        case .anytime: return "Anytime today works"
        case .morning: return "What's on your morning list?"
        case .afternoon: return "What's happening today?"
        case .evening: return "End the day your way"
        }
    }

    /// Default start time (minutes after midnight) used when a time is first switched on.
    var defaultStartMinute: Int {
        switch self {
        case .anytime: return 12 * 60
        case .morning: return 8 * 60
        case .afternoon: return 13 * 60
        case .evening: return 19 * 60
        }
    }

    static func from(minute: Int) -> TimeOfDay {
        if minute < 12 * 60 { return .morning }
        if minute < 17 * 60 { return .afternoon }
        return .evening
    }

    static var scheduled: [TimeOfDay] { [.morning, .afternoon, .evening] }
}

// MARK: - Priority (to-do lists)

enum Priority: String, Codable, CaseIterable, Identifiable {
    case high, medium, low, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .high: return "HIGH"
        case .medium: return "MEDIUM"
        case .low: return "LOW"
        case .none: return "TO-DO"
        }
    }

    var placeholder: String {
        switch self {
        case .high: return "Need focus"
        case .medium: return "Not urgent"
        case .low: return "No rush"
        case .none: return "Add it to your list"
        }
    }

    var symbol: String? {
        switch self {
        case .high: return "arrowtriangle.up.fill"
        case .medium: return "circle.fill"
        case .low: return "arrowtriangle.down.fill"
        case .none: return nil
        }
    }

    /// Sort rank: high first, low last.
    var rank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .none: return 2
        case .low: return 3
        }
    }
}

// MARK: - Colors (raw values; SwiftUI colors live in Theme.swift)

enum Pastel: Int, CaseIterable, Identifiable {
    case lavender = 0, lime, cream, rose, periwinkle, steel, mint, sky, peach, sage
    var id: Int { rawValue }
    static func of(_ raw: Int) -> Pastel { Pastel(rawValue: raw) ?? .lavender }

    /// 0xRRGGBB
    var rgb: Int {
        switch self {
        case .lavender: return 0xBCB2E6
        case .lime: return 0xEDF5A9
        case .cream: return 0xF3EED3
        case .rose: return 0xC86E80
        case .periwinkle: return 0x9A8CF2
        case .steel: return 0x5D8AAC
        case .mint: return 0xA8D8CD
        case .sky: return 0xD3E2F4
        case .peach: return 0xF2C5A6
        case .sage: return 0xD2DDB3
        }
    }
}

/// A task's colour is one of the pastels (0 to 9), or any other colour as `custom` + its RGB value.
enum TaskColor {
    static let custom = 0x1000000

    /// Either kind as 0xRRGGBB.
    static func rgb(_ raw: Int) -> Int { raw >= custom ? raw & 0xFFFFFF : Pastel.of(raw).rgb }
}

// MARK: - Plan tasks (the day plan)

enum TaskStatus: String, Codable {
    case done, skipped
}

struct Subtask: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    /// How long this step gets on the timer. Nothing until it's set.
    var minutes: Int? = nil
}

struct PlanTask: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var emoji: String
    var color: Int
    var minutes: Int
    var timeOfDay: TimeOfDay
    var startMinute: Int? = nil
    /// Calendar weekdays (1 = Sunday … 7 = Saturday). Empty means a one-off task on `date`.
    var repeatDays: [Int] = []
    var date: String? = nil
    var startDate: String
    var endDate: String? = nil
    var excludedDates: [String] = []
    var notes: String = ""
    var subtasks: [Subtask] = []
    var createdAt: Date = Date()
    /// Optional extras. They're only saved once they're used, so tasks from an older Orbit don't look changed.
    var tags: [String]? = nil
    /// Where a task without a start time sits among the others, on the same scale as minutes after midnight (Arrange).
    var order: Double? = nil
    /// The focus timer starts by itself when the task is due.
    var autoStart: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case id, title, emoji, color, minutes, timeOfDay, startMinute, repeatDays, date, startDate, endDate, excludedDates, notes, subtasks, createdAt
        case tags, order, autoStart
    }

    var isRepeating: Bool { !repeatDays.isEmpty }

    func occurs(onKey key: String, weekday: Int) -> Bool {
        if excludedDates.contains(key) { return false }
        if repeatDays.isEmpty { return date == key }
        if key < startDate { return false }
        if let end = endDate, key > end { return false }
        return repeatDays.contains(weekday)
    }

    var repeatSummary: String {
        let days = Set(repeatDays)
        if days.isEmpty { return "Once" }
        if days.count == 7 { return "Every day" }
        if days == Set([2, 3, 4, 5, 6]) { return "Weekdays" }
        if days == Set([1, 7]) { return "Weekends" }
        let symbols = Calendar.current.shortWeekdaySymbols
        return repeatDays.sorted().compactMap { $0 >= 1 && $0 <= 7 ? symbols[$0 - 1] : nil }.joined(separator: ", ")
    }

    /// The same, as it reads on the task card.
    var repeatSentence: String {
        let days = Set(repeatDays)
        if days.isEmpty { return "Just once" }
        if days.count == 7 { return "Every day" }
        if days == Set([2, 3, 4, 5, 6]) { return "Every weekday" }
        if days == Set([1, 7]) { return "Every weekend" }
        if days.count == 1, let day = days.first, day >= 1, day <= 7 { return "Every \(Calendar.current.weekdaySymbols[day - 1])" }
        return repeatSummary
    }

    static func ordering(_ a: PlanTask, _ b: PlanTask) -> Bool {
        Arrange.ordering(a, b)
    }
}

extension PlanTask {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Task"
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "✨"
        color = try c.decodeIfPresent(Int.self, forKey: .color) ?? 0
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 15
        timeOfDay = try c.decodeIfPresent(TimeOfDay.self, forKey: .timeOfDay) ?? .anytime
        startMinute = try c.decodeIfPresent(Int.self, forKey: .startMinute)
        repeatDays = try c.decodeIfPresent([Int].self, forKey: .repeatDays) ?? []
        date = try c.decodeIfPresent(String.self, forKey: .date)
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate) ?? Day.key(Date())
        endDate = try c.decodeIfPresent(String.self, forKey: .endDate)
        excludedDates = try c.decodeIfPresent([String].self, forKey: .excludedDates) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        subtasks = try c.decodeIfPresent([Subtask].self, forKey: .subtasks) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        if let list = try c.decodeIfPresent([String].self, forKey: .tags), !list.isEmpty { tags = list }
        order = try c.decodeIfPresent(Double.self, forKey: .order)
        if try c.decodeIfPresent(Bool.self, forKey: .autoStart) == true { autoStart = true }
    }
}

// MARK: - Routines

/// The tasks that repeat, folded into one card for each part of the day, so the things that are
/// different about a day are easy to find. The Windows app does the same (routines.ts).
enum Routines {
    static func title(_ tod: TimeOfDay) -> String {
        switch tod {
        case .anytime: return "Anytime routine"
        case .morning: return "Morning routine"
        case .afternoon: return "Afternoon routine"
        case .evening: return "Night routine"
        }
    }

    /// Repeats on two or more days a week. Something weekly, like a Monday meeting, stays out in the open.
    static func isRoutine(_ task: PlanTask) -> Bool { Set(task.repeatDays).count >= 2 }

    /// Splits one part of a day into its routine and everything else. A single repeating task isn't worth folding away.
    static func split(_ tasks: [PlanTask]) -> (routine: [PlanTask], rest: [PlanTask]) {
        let routine = tasks.filter(isRoutine)
        if routine.count < 2 { return ([], tasks) }
        return (routine, tasks.filter { !isRoutine($0) })
    }

    struct Progress: Equatable {
        var total: Int
        var done: Int
        var skipped: Int
        /// What to do next: the task that is up next, or else the first one left.
        var next: PlanTask?
        var finished: Bool { done + skipped == total }

        /// "2 of 7 done · Next: Shower"
        var line: String {
            if finished { return skipped > 0 ? "\(done) done · \(skipped) skipped" : "All \(total) done" }
            // Short enough that a phone still shows what's next.
            let count = done + skipped > 0 ? "\(done) of \(total) done" : "\(total) tasks"
            return "\(count) · Next: \(next?.title ?? "")"
        }
    }

    static func progress(_ tasks: [PlanTask], upNext: UUID? = nil, status: (PlanTask) -> TaskStatus?) -> Progress {
        let states = tasks.map(status)
        let left = zip(tasks, states).filter { $0.1 == nil }.map { $0.0 }
        return Progress(total: tasks.count,
                        done: states.filter { $0 == .done }.count,
                        skipped: states.filter { $0 == .skipped }.count,
                        next: left.first { $0.id == upNext } ?? left.first)
    }

    /// One part of a day, without what's finished.
    struct Part: Identifiable {
        let tod: TimeOfDay
        /// Its whole routine, for how far along it is, and the tasks of it that still show here.
        var routine: [PlanTask]
        var routineHere: [PlanTask]
        var rest: [PlanTask]
        /// How many tasks are still to do, folded ones included.
        var left: Int
        var id: TimeOfDay { tod }
    }

    /// What's finished on a day, together at its end. A routine's finished tasks stay together.
    struct Done {
        struct Routine: Identifiable {
            let tod: TimeOfDay
            let tasks: [PlanTask]
            let total: Int
            var id: TimeOfDay { tod }
        }
        var routines: [Routine] = []
        var tasks: [PlanTask] = []
        var done = 0
        var skipped = 0
        var isEmpty: Bool { done + skipped == 0 }
        /// "Done (4) · 1 skipped"
        var title: String {
            if done == 0 { return "Skipped (\(skipped))" }
            return "Done (\(done))" + (skipped > 0 ? " · \(skipped) skipped" : "")
        }
    }

    /// Finished and skipped tasks move out of their part of the day into Done, so what's left is easy to see.
    /// `held` keeps a task where it is for a moment after it's ticked. The Windows app does the same (splitDone in routines.ts).
    static func day(_ tasks: [PlanTask], grouping: Bool, held: Set<String> = [], status: (PlanTask) -> TaskStatus?) -> (parts: [Part], done: Done) {
        func gone(_ task: PlanTask) -> Bool { status(task) != nil && !held.contains(task.id.uuidString) }
        var finished = Done()
        let parts = TimeOfDay.allCases.map { tod -> Part in
            let all = tasks.filter { $0.timeOfDay == tod }
            let routine = grouping ? split(all).routine : []
            let folded = Set(routine.map { $0.id })
            let rest = all.filter { !folded.contains($0.id) }
            let over = routine.filter(gone)
            if !over.isEmpty { finished.routines.append(Done.Routine(tod: tod, tasks: over, total: routine.count)) }
            finished.tasks += rest.filter(gone)
            return Part(tod: tod, routine: routine, routineHere: routine.filter { !gone($0) }, rest: rest.filter { !gone($0) },
                        left: all.filter { status($0) == nil }.count)
        }
        for task in tasks where gone(task) {
            if status(task) == .done { finished.done += 1 } else { finished.skipped += 1 }
        }
        return (parts, finished)
    }

    static func isOpen(_ list: String, _ tod: TimeOfDay) -> Bool {
        list.split(separator: ",").contains { $0 == tod.rawValue }
    }

    static func toggled(_ list: String, _ tod: TimeOfDay) -> String {
        var open = list.split(separator: ",").map(String.init)
        if let i = open.firstIndex(of: tod.rawValue) { open.remove(at: i) } else { open.append(tod.rawValue) }
        return open.joined(separator: ",")
    }
}

// MARK: - To-do lists

struct TodoItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var emoji: String
    var priority: Priority = .none
    var done: Bool = false
    var doneAt: Date? = nil
    var createdAt: Date = Date()
    /// Optional extras. They're only saved once they're used, so items from an older Orbit don't look changed.
    var minutes: Int? = nil
    var notes: String? = nil
    var subtasks: [Subtask]? = nil
    var tags: [String]? = nil

    enum CodingKeys: String, CodingKey { case id, title, emoji, priority, done, doneAt, createdAt, minutes, notes, subtasks, tags }
}

extension TodoItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "✨"
        priority = try c.decodeIfPresent(Priority.self, forKey: .priority) ?? .none
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        doneAt = try c.decodeIfPresent(Date.self, forKey: .doneAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        subtasks = try c.decodeIfPresent([Subtask].self, forKey: .subtasks)
        if let list = try c.decodeIfPresent([String].self, forKey: .tags), !list.isEmpty { tags = list }
    }

    /// A planned task put onto a list. Its length, steps and notes come along.
    init(from task: PlanTask) {
        self.init(title: task.title,
                  emoji: task.emoji,
                  minutes: task.minutes,
                  notes: task.notes.isEmpty ? nil : task.notes,
                  subtasks: task.subtasks.isEmpty ? nil : task.subtasks,
                  tags: task.tags)
    }

    /// This item as a task for one day.
    func planned(on day: String, color: Int) -> PlanTask {
        PlanTask(title: title,
                 emoji: emoji,
                 color: color,
                 minutes: minutes ?? EmojiGuesser.minutes(for: title),
                 timeOfDay: .anytime,
                 date: day,
                 startDate: day,
                 notes: notes ?? "",
                 subtasks: subtasks ?? [],
                 tags: tags)
    }
}

struct TodoList: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var emoji: String
    var templateId: String? = nil
    var isDefault: Bool = false
    var items: [TodoItem] = []

    enum CodingKeys: String, CodingKey { case id, name, emoji, templateId, isDefault, items }
}

extension TodoList {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "List"
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "📝"
        templateId = try c.decodeIfPresent(String.self, forKey: .templateId)
        isDefault = try c.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
        items = try c.decodeIfPresent([TodoItem].self, forKey: .items) ?? []
    }
}

extension TodoList {
    /// Finished items of one day.
    struct DoneDay: Identifiable {
        /// Empty for items an old Orbit finished without a time.
        let key: String
        let items: [TodoItem]
        var id: String { key }
        var title: String { Day.date(fromKey: key).map { Day.shortTitle($0) } ?? "Earlier" }
    }

    /// Finished items by the day they were finished, newest first. The Windows app does the same (doneItems.ts).
    static func doneDays(_ items: [TodoItem]) -> [DoneDay] {
        let days = Dictionary(grouping: items.filter { $0.done }) { $0.doneAt.map { Day.key($0) } ?? "" }
        return days.keys.sorted(by: >).map { key in
            DoneDay(key: key, items: (days[key] ?? []).sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) })
        }
    }
}

// MARK: - Mood & reflection

struct MoodEntry: Codable, Hashable {
    var mood: Int
    var wentWell: String = ""
    var tomorrow: String = ""
    var updatedAt: Date = Date()
}

enum Mood {
    static let emojis = ["🌪️", "🥱", "😐", "🙂", "🤩"]
    static let labels = ["Overwhelmed", "Drained", "Okay", "Good", "Great"]

    static func emoji(_ index: Int) -> String {
        emojis[max(0, min(emojis.count - 1, index))]
    }

    static func label(_ index: Int) -> String {
        labels[max(0, min(labels.count - 1, index))]
    }
}

// MARK: - Settings & app data

struct AppSettings: Codable, Hashable {
    var notifications: Bool = true
    var leadMinutes: Int = 10
    var gentleStreaks: Bool = true
    var haptics: Bool = true
    var showCompleted: Bool = true
    /// Fold repeating tasks into morning, afternoon and night routines.
    var groupRoutines: Bool = true
    /// The routines left open, like "morning,evening".
    var openRoutines: String = ""
    /// The day on which "Not now" was pressed on the leftovers card.
    var leftoversLater: String = ""
    /// "dark", "light" or "auto", which follows the phone.
    var theme: String = "dark"
    /// FontChoice
    var font: String = "orbit"
    /// DoneSound, played when something is finished.
    var doneSound: String = "chime"
    /// Whether Gemini may guess points for new tasks, which sends it their names: "yes", "no", or nothing until you've said.
    var geminiPoints: String = ""

    enum CodingKeys: String, CodingKey { case notifications, leadMinutes, gentleStreaks, haptics, showCompleted, groupRoutines, openRoutines, leftoversLater, theme, font, doneSound, geminiPoints }
}

extension AppSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        notifications = try c.decodeIfPresent(Bool.self, forKey: .notifications) ?? true
        leadMinutes = try c.decodeIfPresent(Int.self, forKey: .leadMinutes) ?? 10
        gentleStreaks = try c.decodeIfPresent(Bool.self, forKey: .gentleStreaks) ?? true
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? true
        showCompleted = try c.decodeIfPresent(Bool.self, forKey: .showCompleted) ?? true
        groupRoutines = try c.decodeIfPresent(Bool.self, forKey: .groupRoutines) ?? true
        openRoutines = try c.decodeIfPresent(String.self, forKey: .openRoutines) ?? ""
        leftoversLater = try c.decodeIfPresent(String.self, forKey: .leftoversLater) ?? ""
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? "dark"
        font = try c.decodeIfPresent(String.self, forKey: .font) ?? "orbit"
        doneSound = try c.decodeIfPresent(String.self, forKey: .doneSound) ?? "chime"
        geminiPoints = try c.decodeIfPresent(String.self, forKey: .geminiPoints) ?? ""
    }
}

struct AppData: Codable, Equatable {
    var userName: String = ""
    var onboarded: Bool = false
    var tasks: [PlanTask] = []
    /// dateKey -> taskId -> status
    var status: [String: [String: TaskStatus]] = [:]
    /// "dateKey|taskId" -> completed subtask ids
    var subtaskDone: [String: [String]] = [:]
    var lists: [TodoList] = [TodoList(name: "To-do", emoji: "✅", isDefault: true)]
    var moods: [String: MoodEntry] = [:]
    var activeDays: [String] = []
    var totalCompleted: Int = 0
    var bestStreak: Int = 0
    var unlockedMilestones: [Int] = []
    var focusMinutes: [String: Int] = [:]
    var dismissedTips: [String] = []
    var settings: AppSettings = AppSettings()
    /// The game's records by their sync key, like "earn/<day>|<task>": points, goals, probes (docs/game.md, GameRules).
    var game: [String: JSONValue] = [:]

    enum CodingKeys: String, CodingKey {
        case userName, onboarded, tasks, status, subtaskDone, lists, moods, activeDays, totalCompleted, bestStreak, unlockedMilestones, focusMinutes, dismissedTips, settings, game
    }
}

extension AppData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userName = try c.decodeIfPresent(String.self, forKey: .userName) ?? ""
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        tasks = try c.decodeIfPresent([PlanTask].self, forKey: .tasks) ?? []
        status = try c.decodeIfPresent([String: [String: TaskStatus]].self, forKey: .status) ?? [:]
        subtaskDone = try c.decodeIfPresent([String: [String]].self, forKey: .subtaskDone) ?? [:]
        let decodedLists = try c.decodeIfPresent([TodoList].self, forKey: .lists) ?? []
        lists = decodedLists.isEmpty ? [TodoList(name: "To-do", emoji: "✅", isDefault: true)] : decodedLists
        moods = try c.decodeIfPresent([String: MoodEntry].self, forKey: .moods) ?? [:]
        activeDays = try c.decodeIfPresent([String].self, forKey: .activeDays) ?? []
        totalCompleted = try c.decodeIfPresent(Int.self, forKey: .totalCompleted) ?? 0
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        unlockedMilestones = try c.decodeIfPresent([Int].self, forKey: .unlockedMilestones) ?? []
        focusMinutes = try c.decodeIfPresent([String: Int].self, forKey: .focusMinutes) ?? [:]
        dismissedTips = try c.decodeIfPresent([String].self, forKey: .dismissedTips) ?? []
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        game = try c.decodeIfPresent([String: JSONValue].self, forKey: .game) ?? [:]
    }
}

// MARK: - Milestones

struct Milestone: Identifiable, Hashable {
    let days: Int
    let name: String
    let palette: Int
    var id: Int { days }

    static let all: [Milestone] = [
        Milestone(days: 1, name: "Spark", palette: 0),
        Milestone(days: 3, name: "Ember", palette: 1),
        Milestone(days: 7, name: "Moonrise", palette: 2),
        Milestone(days: 14, name: "Comet", palette: 3),
        Milestone(days: 30, name: "Nebula", palette: 4),
        Milestone(days: 60, name: "Aurora", palette: 5),
        Milestone(days: 100, name: "Supernova", palette: 6),
        Milestone(days: 365, name: "Full Orbit", palette: 7),
    ]

    /// The furthest milestone reached so far. It stays when a streak ends, as the unlocked icons do.
    static func reached(_ unlocked: [Int]) -> Milestone? {
        all.last { unlocked.contains($0.days) }
    }

    static func next(after streak: Int) -> Milestone? {
        all.first { $0.days > streak }
    }

    static let completionGoals = [1, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000]

    static func nextCompletionGoal(after count: Int) -> Int {
        completionGoals.first { $0 > count } ?? (count + 1000)
    }
}

// MARK: - Streaks

enum Streaks {
    /// Counts active days ending today (or yesterday, since today isn't over yet).
    /// Gentle mode forgives a single missed day between active days, and days on a break don't count either way.
    static func current(active: Set<String>, today: Date, gentle: Bool, calendar: Calendar = .current, resting: (String) -> Bool = { _ in false }) -> Int {
        var day = calendar.startOfDay(for: today)
        if !active.contains(Day.key(day, calendar: calendar)) && !resting(Day.key(day, calendar: calendar)) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        var misses = 0
        var steps = 0
        while steps < 4000 {
            steps += 1
            if active.contains(Day.key(day, calendar: calendar)) {
                count += 1
                misses = 0
            } else if !resting(Day.key(day, calendar: calendar)) {
                misses += 1
                if !gentle || misses > 1 { break }
            }
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }
}

// MARK: - Date helpers

enum Day {
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(fromKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = 12
        return calendar.date(from: comps)
    }

    static func start(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }

    static func add(_ days: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func weekday(_ date: Date) -> Int { Calendar.current.component(.weekday, from: date) }

    static func isToday(_ date: Date) -> Bool { Calendar.current.isDateInToday(date) }

    static func same(_ a: Date, _ b: Date) -> Bool { Calendar.current.isDate(a, inSameDayAs: b) }

    static func startOfWeek(_ date: Date) -> Date {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: date)
        let diff = (wd - cal.firstWeekday + 7) % 7
        return cal.startOfDay(for: cal.date(byAdding: .day, value: -diff, to: date) ?? date)
    }

    static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func date(_ day: Date, minute: Int) -> Date {
        let m = max(0, min(24 * 60 - 1, minute))
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day) ?? day
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    static func timeString(_ minute: Int) -> String {
        timeFormatter.string(from: date(Date(), minute: minute))
    }

    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes)m" }
        if minutes % 60 == 0 { return "\(minutes / 60)h" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    /// "15 minutes", "1 hour 30 minutes"
    static func longDuration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        var parts: [String] = []
        if h > 0 { parts.append(h == 1 ? "1 hour" : "\(h) hours") }
        if m > 0 || h == 0 { parts.append(m == 1 ? "1 minute" : "\(m) minutes") }
        return parts.joined(separator: " ")
    }

    /// "Today", "Tomorrow", "Yesterday" or nothing.
    static func nearby(_ date: Date) -> String? {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return nil
    }

    private static func format(_ template: String, _ date: Date) -> String {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    /// "Today · Thursday 17 December", in the order the phone's region uses.
    static func fullTitle(_ date: Date) -> String {
        [nearby(date), format("EEEEdMMMM", date)].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Today" or "Thu 17 Dec"
    static func shortTitle(_ date: Date) -> String { nearby(date) ?? format("EEEdMMM", date) }

    static func weekdayName(_ date: Date) -> String { format("EEEE", date) }

    static func weekdayLetter(_ date: Date) -> String {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        let i = weekday(date) - 1
        return i >= 0 && i < symbols.count ? symbols[i] : ""
    }
}
