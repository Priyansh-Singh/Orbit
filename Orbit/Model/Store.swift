import Foundation
import SwiftUI
import UserNotifications

/// Single source of truth. Persists to a JSON file in Application Support.
final class AppStore: ObservableObject {
    /// The store the app uses (the self-test makes its own).
    static let live = AppStore()

    @Published private(set) var data: AppData
    @Published var pendingTrophy: Milestone?
    @Published var notificationStatus: UNAuthorizationStatus = .notDetermined
    /// Points, goals and planets as the rules see them now. Nothing until they've been worked out once.
    @Published private(set) var game: GameView?
    /// Something that was just ticked off here, to show what it paid.
    @Published var justPaid: JustPaid?

    struct JustPaid: Equatable {
        let day: String
        let id: UUID
    }

    private let fileURL: URL
    private let isDemo: Bool
    private var saveScheduled = false
    /// One at a time, so an older copy never lands on top of a newer one.
    private static let saving = DispatchQueue(label: "app.orbit.save", qos: .utility)
    private var rescheduleWork: DispatchWorkItem?

    /// Counts local edits; sync uses it to tell its own updates from the user's.
    private(set) var changeCount = 0
    /// Called after every local edit (sync listens to push changes).
    var onLocalChange: (() -> Void)?

    private let rules: GameRules
    /// Goes up when the game's records change here and not in the rules, so they read them again.
    private var gameGeneration = 0
    private var gameBusy = false
    private var gameAgain = false
    private var gameTicked = false
    /// What's waiting to be done, and what's being done right now.
    private var gameActions: [GameAction] = []
    private var gameDoing: [GameAction] = []
    /// Counts the rounds, so an answer that comes too late is left alone.
    private var gameRound = 0

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("orbit-data.json")
        rules = .shared
        isDemo = Demo.isActive
        if isDemo {
            data = Demo.sampleData()
            if Demo.name == "day-toast" { pendingTrophy = Milestone.all[1] }
        } else if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = decoded
        } else {
            data = AppData()
        }
        Haptics.enabled = data.settings.haptics
        DispatchQueue.main.async { [weak self] in self?.refreshGame() }
    }

    // MARK: Persistence

    private func mutate(_ change: (inout AppData) -> Void) {
        change(&data)
        changeCount += 1
        scheduleSave()
        onLocalChange?()
        refreshGame()
    }

    /// Replaces the data with a copy merged from the sync folder.
    func applySynced(_ newData: AppData) {
        data = newData
        Haptics.enabled = data.settings.haptics
        scheduleSave()
        rescheduleNotifications()
        gameGeneration += 1
        refreshGame()
    }

    /// In-memory store for the sync self-test. Never touches the real data file.
    init(testData: AppData) {
        fileURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("orbit-test-\(UUID().uuidString).json")
        isDemo = true
        // Its own copy of the rules, because they remember the records they were given.
        rules = GameRules()
        data = testData
    }

    // MARK: The game (GameRules, docs/game.md)

    /// Works out what follows from the last change: points for what's ticked, levels, stages. It runs away from the
    /// main thread, one round at a time, and a change that comes in meanwhile gets a round of its own.
    func refreshGame() {
        guard data.onboarded else {
            game = nil
            return
        }
        guard !gameBusy else {
            gameAgain = true
            return
        }
        gameBusy = true
        gameAgain = false
        gameRound += 1
        gameDoing = gameActions
        gameActions = []
        let ticked = gameTicked, round = gameRound, generation = gameGeneration
        gameTicked = false
        rules.run(GameInput(data, ticked: ticked), records: data.game, generation: generation, actions: gameDoing) { [weak self] answer in
            guard let self = self, self.gameRound == round else { return }
            self.gameBusy = false
            let doing = self.gameDoing
            self.gameDoing = []
            guard self.gameGeneration == generation else {
                // The records changed meanwhile, by a sync for example. The same again, with the new ones.
                self.gameActions = doing + self.gameActions
                self.gameTicked = self.gameTicked || ticked
                self.refreshGame()
                return
            }
            if let answer = answer { self.take(answer) }
            if self.gameAgain || !self.gameActions.isEmpty { self.refreshGame() }
        }
    }

    /// Finishes whatever is still being worked out, before iOS puts the app to sleep.
    func settleGame() {
        guard data.onboarded, gameBusy || !gameActions.isEmpty else { return }
        let actions = gameDoing + gameActions
        gameRound += 1
        gameBusy = false
        gameAgain = false
        gameDoing = []
        gameActions = []
        // The round that's running may have changed the rules' own copy already.
        gameGeneration += 1
        if let answer = rules.runAndWait(GameInput(data, ticked: gameTicked), records: data.game, generation: gameGeneration, actions: actions) { take(answer) }
        gameTicked = false
    }

    private func take(_ answer: GameRules.Answer) {
        if !answer.changes.isEmpty {
            var records = data.game
            for (key, value) in answer.changes {
                if value == .null { records[key] = nil } else { records[key] = value }
            }
            if records != data.game {
                data.game = records
                changeCount += 1
                scheduleSave()
                onLocalChange?()
            }
        }
        if game != answer.view { game = answer.view }
    }

    /// Something the person does in the game, like sending a probe.
    func play(_ actions: GameAction...) {
        gameActions += actions
        refreshGame()
    }

    /// Writes records as they are, without the rules.
    private func write(_ change: (inout [String: JSONValue]) -> Void) {
        gameGeneration += 1
        mutate { change(&$0.game) }
    }

    /// Saves goals just as they are in the form: what was taken out there goes from the record too.
    func saveGoals(_ goals: [(id: String, goal: [String: JSONValue])], first: String? = nil) {
        let today = Day.key(Date())
        gameGeneration += 1
        mutate { d in
            for entry in goals { d.game["goal/\(entry.id)"] = .object(entry.goal) }
            let title = (first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty, let goal = goals.first {
                let task = AppStore.simple(title, on: today, minutes: 5)
                d.tasks.append(task)
                d.game["link/\(task.id.uuidString)"] = .string(goal.id)
            }
        }
    }

    private static func simple(_ title: String, on day: String, minutes: Int) -> PlanTask {
        PlanTask(title: title, emoji: EmojiGuesser.emoji(for: title), color: title.count % 10, minutes: minutes, timeOfDay: .anytime, date: day, startDate: day)
    }

    /// A small task for today, with nothing but its name and its goal.
    func addSimple(_ title: String, goal: String?, minutes: Int = 10) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let task = AppStore.simple(clean, on: Day.key(Date()), minutes: minutes)
        gameGeneration += 1
        mutate { d in
            d.tasks.append(task)
            if let goal = goal { d.game["link/\(task.id.uuidString)"] = .string(goal) }
        }
        rescheduleNotifications()
    }

    /// A word for a new planet, so it's unlike any other.
    func newWord(for title: String) -> String { rules.word(for: title) }

    /// What something would be worth, before it's a task, and which goal it's probably for.
    func look(at title: String, minutes: Int) async -> (price: GameView.Price?, goal: String?) {
        guard data.onboarded, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return (price: nil, goal: nil) }
        let input = GameInput(data)
        return await withCheckedContinuation { done in
            rules.look(at: title, minutes: minutes, input: input) { price, goal in done.resume(returning: (price: price, goal: goal)) }
        }
    }

    /// The next day something is on and still open, within two weeks for what repeats.
    func nextDay(of task: PlanTask, from today: Date = Date()) -> Date? {
        for i in 0..<15 {
            let day = Day.add(i, to: Day.start(today))
            if task.occurs(onKey: Day.key(day), weekday: Day.weekday(day)) && status(of: task, on: day) == nil { return day }
        }
        guard !task.isRepeating, let day = task.date.flatMap({ Day.date(fromKey: $0) }), day > today, status(of: task, on: day) == nil else { return nil }
        return day
    }

    /// The goal a task is for.
    func goal(of id: UUID) -> GameGoal? { game?.goal(data.game["link/\(id.uuidString)"]?.text) }

    func setGoal(_ goal: String?, for id: UUID) {
        guard goal != data.game["link/\(id.uuidString)"]?.text else { return }
        play(.link(task: id, goal: goal))
    }

    /// Whether a note or a level has been read.
    func hasSeen(_ key: String) -> Bool { data.game["seen/\(key)"] != nil }

    /// Forgets points, goals and planets, here and on every synced device.
    func clearGame() {
        write { $0 = [:] }
    }

    /// Does what an idea from the check-in says, and answers with what happened.
    func take(_ idea: GameView.Idea, from day: String) -> String {
        let today = Day.key(Date())
        var said = "Done"
        func number(_ value: JSONValue?, _ range: ClosedRange<Int>) -> Int? { value?.intValue.flatMap { range.contains($0) ? $0 : nil } }
        func dayKey(_ value: JSONValue?) -> String? { value?.text.flatMap { $0.count == 10 && Day.date(fromKey: $0) != nil ? $0 : nil } }
        if let add = idea.add, let title = add["title"]?.text, !title.isEmpty {
            let on = max(today, dayKey(add["day"]) ?? today)
            let start = number(add["start"], 0...1439)
            var task = AppStore.simple(title, on: on, minutes: number(add["minutes"], 1...600) ?? EmojiGuesser.minutes(for: title))
            if let emoji = add["emoji"]?.text, !emoji.isEmpty { task.emoji = emoji }
            task.timeOfDay = start.map { TimeOfDay.from(minute: $0) } ?? add["tod"]?.text.flatMap { TimeOfDay(rawValue: $0) } ?? .anytime
            task.startMinute = start
            task.notes = add["notes"]?.text ?? ""
            if case .array(let steps)? = add["steps"] { task.subtasks = steps.compactMap { $0.text }.prefix(12).map { Subtask(title: $0) } }
            gameGeneration += 1
            mutate { d in
                d.tasks.append(task)
                if let goal = add["goal"]?.text, d.game["goal/\(goal)"] != nil { d.game["link/\(task.id.uuidString)"] = .string(goal) }
            }
            if let points = number(add["p"], 1...10) { play(.price(id: task.id, points: points, why: add["why"]?.text ?? "", big: false, by: "claude")) }
            said = on == today ? "Added to today" : on == Day.key(Day.add(1, to: Date())) ? "Added to tomorrow" : "Added to your plan"
        } else if let change = idea.change {
            guard let id = change["task"]?.text.flatMap({ UUID(uuidString: $0) }), let task = self.task(withId: id) else {
                play(.idea(day: day, id: idea.id, taken: true))
                return "That task is gone already"
            }
            let from = dayKey(change["day"]) ?? task.date ?? today
            let to = max(today, dayKey(change["to"]) ?? from)
            if change["drop"]?.isTrue == true {
                let date = Day.date(fromKey: from) ?? Date()
                if status(of: task, on: date) != .skipped { toggleSkip(task, on: date) }
                said = "Skipped"
            } else {
                var next = task
                if let minutes = number(change["minutes"], 1...600) { next.minutes = minutes }
                if let start = number(change["start"], 0...1439) {
                    next.startMinute = start
                    next.timeOfDay = TimeOfDay.from(minute: start)
                } else if let tod = change["tod"]?.text.flatMap({ TimeOfDay(rawValue: $0) }) {
                    next.startMinute = nil
                    next.timeOfDay = tod
                } else if change["start"] == .null {
                    next.startMinute = nil
                }
                next.order = nil
                if task.isRepeating {
                    // Only that day's one changes. The routine stays.
                    next = AppStore.single(next, on: to)
                    gameGeneration += 1
                    mutate { d in
                        if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].excludedDates.append(from) }
                        d.tasks.append(next)
                        AppStore.inherit(&d.game, from: task.id, to: next.id)
                    }
                } else {
                    next.date = to
                    update(next)
                }
                said = to == from ? "Changed" : "Moved"
            }
            rescheduleNotifications()
        }
        play(.idea(day: day, id: idea.id, taken: true))
        return said
    }

    /// One day of a routine as a task of its own.
    private static func single(_ task: PlanTask, on day: String) -> PlanTask {
        var copy = task
        copy.id = UUID()
        copy.repeatDays = []
        copy.date = day
        copy.startDate = day
        copy.endDate = nil
        copy.excludedDates = []
        copy.createdAt = Date()
        return copy
    }

    /// A copy of a task keeps its price and its goal.
    private static func inherit(_ game: inout [String: JSONValue], from: UUID, to: UUID) {
        for kind in ["price", "link", "moved"] {
            if let value = game["\(kind)/\(from.uuidString)"] { game["\(kind)/\(to.uuidString)"] = value }
        }
    }

    /// Counts how often something is put off. After three times it's worth a point more.
    private static func putOff(_ game: inout [String: JSONValue], _ id: UUID, from: String, to: String) {
        guard to > from else { return }
        let key = "moved/\(id.uuidString)"
        game[key] = .int((game[key]?.intValue ?? 0) + 1)
    }

    private func scheduleSave() {
        guard !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self else { return }
            self.saveScheduled = false
            self.saveNow()
        }
    }

    /// `wait` is for when the app may be put to sleep right after.
    func saveNow(wait: Bool = false) {
        guard !isDemo else { return }
        WidgetBridge.publishSoon()
        let snapshot = data
        let url = fileURL
        let write = {
            if let encoded = try? JSONEncoder().encode(snapshot) {
                try? encoded.write(to: url, options: .atomic)
            }
        }
        if wait { Self.saving.sync(execute: write) } else { Self.saving.async(execute: write) }
    }

    // MARK: Derived values

    var userName: String { data.userName }
    var settings: AppSettings { data.settings }

    var currentStreak: Int {
        Streaks.current(active: Set(data.activeDays), today: Date(), gentle: data.settings.gentleStreaks, resting: GameRecords.breaks(data.game))
    }

    var gems: Int { data.totalCompleted }

    func task(withId id: UUID) -> PlanTask? {
        data.tasks.first { $0.id == id }
    }

    func tasks(on date: Date) -> [PlanTask] {
        let key = Day.key(date)
        let wd = Day.weekday(date)
        return data.tasks.filter { $0.occurs(onKey: key, weekday: wd) }
    }

    func tasks(on date: Date, in tod: TimeOfDay) -> [PlanTask] {
        tasks(on: date).filter { $0.timeOfDay == tod }.sorted(by: PlanTask.ordering)
    }

    func status(of task: PlanTask, on date: Date) -> TaskStatus? {
        data.status[Day.key(date)]?[task.id.uuidString]
    }

    func dayProgress(on date: Date) -> (done: Int, skipped: Int, total: Int) {
        let all = tasks(on: date)
        let map = data.status[Day.key(date)] ?? [:]
        var done = 0
        var skipped = 0
        for t in all {
            switch map[t.id.uuidString] {
            case .some(.done): done += 1
            case .some(.skipped): skipped += 1
            case .none: break
            }
        }
        return (done, skipped, all.count)
    }

    /// The first unfinished timed task of today that is happening now or next.
    func upNextTaskId(on date: Date) -> UUID? {
        guard Day.isToday(date) else { return nil }
        let now = Day.minuteOfDay(Date())
        let candidates = tasks(on: date)
            .filter { $0.startMinute != nil && status(of: $0, on: date) == nil }
            .sorted(by: PlanTask.ordering)
        return candidates.first { ($0.startMinute ?? 0) + $0.minutes >= now }?.id
    }

    func completedCount(on date: Date) -> Int {
        let key = Day.key(date)
        let taskDone = (data.status[key] ?? [:]).values.filter { $0 == .done }.count
        var todoDone = 0
        for list in data.lists {
            for item in list.items where item.done {
                if let d = item.doneAt, Day.same(d, date) { todoDone += 1 }
            }
        }
        return taskDone + todoDone
    }

    // MARK: Task status

    /// Returns true when the task became done (so the caller can celebrate).
    @discardableResult
    func toggleDone(_ task: PlanTask, on date: Date) -> Bool {
        let key = Day.key(date)
        let id = task.id.uuidString
        let current = data.status[key]?[id]
        let becomesDone = current != .done
        gameTicked = gameTicked || becomesDone
        justPaid = becomesDone ? JustPaid(day: key, id: task.id) : nil
        mutate { d in
            var map = d.status[key] ?? [:]
            if becomesDone {
                map[id] = .done
                d.totalCompleted += 1
            } else {
                map[id] = nil
                d.totalCompleted = max(0, d.totalCompleted - 1)
            }
            d.status[key] = map.isEmpty ? nil : map
        }
        if becomesDone {
            DoneSound.finished()
            registerActivity(on: date)
        }
        rescheduleNotifications()
        return becomesDone
    }

    func toggleSkip(_ task: PlanTask, on date: Date) {
        let key = Day.key(date)
        let id = task.id.uuidString
        let current = data.status[key]?[id]
        mutate { d in
            var map = d.status[key] ?? [:]
            if current == .skipped {
                map[id] = nil
            } else {
                if current == .done { d.totalCompleted = max(0, d.totalCompleted - 1) }
                map[id] = .skipped
            }
            d.status[key] = map.isEmpty ? nil : map
        }
        rescheduleNotifications()
    }

    func isSubtaskDone(_ sub: Subtask, of task: PlanTask, on date: Date) -> Bool {
        data.subtaskDone[Day.key(date) + "|" + task.id.uuidString]?.contains(sub.id.uuidString) ?? false
    }

    func toggleSubtask(_ sub: Subtask, of task: PlanTask, on date: Date) {
        let key = Day.key(date) + "|" + task.id.uuidString
        let sid = sub.id.uuidString
        mutate { d in
            var done = d.subtaskDone[key] ?? []
            if let i = done.firstIndex(of: sid) { done.remove(at: i) } else { done.append(sid) }
            d.subtaskDone[key] = done.isEmpty ? nil : done
        }
    }

    // MARK: Task CRUD

    /// `like` is what it came from, whose price and goal it keeps.
    func add(_ task: PlanTask, like: UUID? = nil) {
        if like != nil { gameGeneration += 1 }
        mutate { d in
            d.tasks.append(task)
            if let like = like { AppStore.inherit(&d.game, from: like, to: task.id) }
        }
        rescheduleNotifications()
    }

    func update(_ task: PlanTask) {
        mutate { d in
            if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i] = task }
        }
        rescheduleNotifications()
    }

    /// Removes a task. For a repeating task with `onlyOn`, only that day is removed.
    func delete(_ task: PlanTask, onlyOn date: Date?) {
        mutate { d in
            guard let i = d.tasks.firstIndex(where: { $0.id == task.id }) else { return }
            if let date = date, d.tasks[i].isRepeating {
                d.tasks[i].excludedDates.append(Day.key(date))
            } else {
                d.tasks.remove(at: i)
            }
        }
        rescheduleNotifications()
    }

    /// Moves today's occurrence to tomorrow, without guilt.
    func moveToTomorrow(_ task: PlanTask, from date: Date) {
        move(task, from: date, to: Day.add(1, to: date))
    }

    /// Moves a task to another day. For a repeating task only this day's one moves; the routine stays.
    func move(_ task: PlanTask, from date: Date, to day: Date) {
        let target = Day.key(day)
        guard target != Day.key(date) else { return }
        gameGeneration += 1
        if task.isRepeating {
            var copy = task
            copy.id = UUID()
            copy.repeatDays = []
            copy.date = target
            copy.startDate = target
            copy.endDate = nil
            copy.order = nil
            copy.excludedDates = []
            copy.createdAt = Date()
            mutate { d in
                if let i = d.tasks.firstIndex(where: { $0.id == task.id }) {
                    d.tasks[i].excludedDates.append(Day.key(date))
                }
                d.tasks.append(copy)
                AppStore.inherit(&d.game, from: task.id, to: copy.id)
            }
        } else {
            mutate { d in
                if let i = d.tasks.firstIndex(where: { $0.id == task.id }) {
                    d.tasks[i].date = target
                    d.tasks[i].order = nil
                }
                AppStore.putOff(&d.game, task.id, from: Day.key(date), to: target)
            }
        }
        rescheduleNotifications()
    }

    /// Puts a dragged task in its new place, on another day too if `day` says so. A routine can change for good, or only on this day.
    func place(_ task: PlanTask, on date: Date, at spot: Arrange.Spot, onlyThis: Bool = false) {
        guard task.isRepeating && onlyThis && Arrange.changesTime(task, spot) else {
            update(Arrange.placed(task, at: spot))
            return
        }
        let key = Day.key(date)
        var copy = Arrange.placed(task, at: spot)
        copy.id = UUID()
        copy.repeatDays = []
        copy.date = key
        copy.startDate = key
        copy.endDate = nil
        copy.excludedDates = []
        copy.createdAt = Date()
        gameGeneration += 1
        mutate { d in
            if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].excludedDates.append(key) }
            d.tasks.append(copy)
            AppStore.inherit(&d.game, from: task.id, to: copy.id)
            // What was already ticked today comes along.
            if let status = d.status[key]?[task.id.uuidString] {
                d.status[key]?[task.id.uuidString] = nil
                d.status[key]?[copy.id.uuidString] = status
            }
            if let steps = d.subtaskDone["\(key)|\(task.id.uuidString)"] {
                d.subtaskDone["\(key)|\(task.id.uuidString)"] = nil
                d.subtaskDone["\(key)|\(copy.id.uuidString)"] = steps
            }
        }
        rescheduleNotifications()
    }

    // MARK: Leftovers and tags

    var leftovers: [Leftovers.Item] { Leftovers.find(data) }

    /// Moves unfinished tasks from earlier days to `date`.
    func carryOver(_ items: [Leftovers.Item], to date: Date) {
        guard !items.isEmpty else { return }
        let ids = Set(items.map { $0.id }), key = Day.key(date)
        gameGeneration += 1
        mutate { d in
            for item in items { AppStore.putOff(&d.game, item.task.id, from: item.task.date ?? key, to: key) }
            d.tasks = d.tasks.map { ids.contains($0.id) ? Leftovers.carried($0, to: key) : $0 }
        }
        rescheduleNotifications()
    }

    var tags: [String] { Tags.all(in: data) }

    /// Takes a task off this day and puts it on a list. A routine only leaves this day.
    func moveToList(_ task: PlanTask, from date: Date, list listId: UUID) {
        guard data.lists.contains(where: { $0.id == listId }) else { return }
        addItem(TodoItem(from: task), to: listId, like: task.id)
        delete(task, onlyOn: task.isRepeating ? date : nil)
    }

    // MARK: Lists

    var lists: [TodoList] { data.lists }

    func list(withId id: UUID) -> TodoList? { data.lists.first { $0.id == id } }

    @discardableResult
    func addList(name: String, emoji: String, templateId: String? = nil) -> UUID {
        let list = TodoList(name: name, emoji: emoji, templateId: templateId)
        mutate { $0.lists.append(list) }
        return list.id
    }

    func renameList(_ id: UUID, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate { d in
            if let i = d.lists.firstIndex(where: { $0.id == id }) { d.lists[i].name = clean }
        }
    }

    func deleteList(_ id: UUID) {
        mutate { d in
            d.lists.removeAll { $0.id == id && !$0.isDefault }
        }
    }

    func addItem(_ title: String, emoji: String? = nil, priority: Priority, to listId: UUID) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let item = TodoItem(title: clean, emoji: emoji ?? EmojiGuesser.emoji(for: clean, fallback: "📝"), priority: priority)
        mutate { d in
            if let i = d.lists.firstIndex(where: { $0.id == listId }) { d.lists[i].items.append(item) }
        }
    }

    func addItem(_ item: TodoItem, to listId: UUID, like: UUID? = nil) {
        if like != nil { gameGeneration += 1 }
        mutate { d in
            if let i = d.lists.firstIndex(where: { $0.id == listId }) { d.lists[i].items.append(item) }
            if let like = like { AppStore.inherit(&d.game, from: like, to: item.id) }
        }
    }

    /// Saves an edited item, on another list if that's where it goes now.
    func updateItem(_ item: TodoItem, from listId: UUID, to target: UUID) {
        if listId == target {
            updateItem(item.id, in: listId) { $0 = item }
        } else if data.lists.contains(where: { $0.id == target }) {
            mutate { d in
                if let i = d.lists.firstIndex(where: { $0.id == listId }) { d.lists[i].items.removeAll { $0.id == item.id } }
                if let i = d.lists.firstIndex(where: { $0.id == target }) { d.lists[i].items.append(item) }
            }
        }
    }

    private func updateItem(_ itemId: UUID, in listId: UUID, _ change: (inout TodoItem) -> Void) {
        mutate { d in
            guard let li = d.lists.firstIndex(where: { $0.id == listId }),
                  let ii = d.lists[li].items.firstIndex(where: { $0.id == itemId }) else { return }
            change(&d.lists[li].items[ii])
        }
    }

    @discardableResult
    func toggleItem(_ itemId: UUID, in listId: UUID) -> Bool {
        var becameDone = false
        gameTicked = true
        updateItem(itemId, in: listId) { item in
            item.done.toggle()
            item.doneAt = item.done ? Date() : nil
            becameDone = item.done
        }
        mutate { d in
            d.totalCompleted = max(0, d.totalCompleted + (becameDone ? 1 : -1))
        }
        justPaid = becameDone ? JustPaid(day: Day.key(Date()), id: itemId) : nil
        if becameDone {
            DoneSound.finished()
            registerActivity(on: Date())
        }
        return becameDone
    }

    func setPriority(_ priority: Priority, item itemId: UUID, in listId: UUID) {
        updateItem(itemId, in: listId) { $0.priority = priority }
    }

    func deleteItem(_ itemId: UUID, in listId: UUID) {
        mutate { d in
            if let li = d.lists.firstIndex(where: { $0.id == listId }) {
                d.lists[li].items.removeAll { $0.id == itemId }
            }
        }
    }

    func clearCompleted(in listId: UUID) {
        mutate { d in
            if let li = d.lists.firstIndex(where: { $0.id == listId }) {
                d.lists[li].items.removeAll { $0.done }
            }
        }
    }

    /// Puts a to-do onto today's plan (Anytime).
    func scheduleToday(_ item: TodoItem) {
        add(item.planned(on: Day.key(Date()), color: Pastel.allCases.randomElement()?.rawValue ?? 0), like: item.id)
    }

    // MARK: Mood

    func mood(on date: Date) -> MoodEntry? { data.moods[Day.key(date)] }

    func setMood(_ entry: MoodEntry, on date: Date) {
        mutate { $0.moods[Day.key(date)] = entry }
        registerActivity(on: date)
    }

    // MARK: Focus

    /// Counts focused minutes, for the day and for the task they went into.
    func addFocus(minutes: Int, task: UUID? = nil, on date: Date = Date()) {
        guard minutes > 0 else { return }
        let key = Day.key(date)
        if task != nil { gameGeneration += 1 }
        mutate { d in
            d.focusMinutes[key, default: 0] += minutes
            guard let task = task else { return }
            let time = "time/\(key)|\(task.uuidString)"
            d.game[time] = .int((d.game[time]?.intValue ?? 0) + minutes)
        }
        registerActivity(on: date)
    }

    func focusMinutes(on date: Date) -> Int { data.focusMinutes[Day.key(date)] ?? 0 }

    // MARK: Streaks & milestones

    func registerActivity(on date: Date) {
        if date > Date() && !Day.isToday(date) { return }
        let key = Day.key(date)
        if !data.activeDays.contains(key) {
            mutate { $0.activeDays.append(key) }
        }
        checkMilestones()
    }

    func checkMilestones() {
        let streak = currentStreak
        var newly: Milestone?
        if streak > data.bestStreak || Milestone.all.contains(where: { streak >= $0.days && !data.unlockedMilestones.contains($0.days) }) {
            mutate { d in
                d.bestStreak = max(d.bestStreak, streak)
                for m in Milestone.all where streak >= m.days && !d.unlockedMilestones.contains(m.days) {
                    d.unlockedMilestones.append(m.days)
                    newly = m
                }
            }
        }
        if let m = newly {
            pendingTrophy = m
            Haptics.success()
        }
    }

    func isUnlocked(_ m: Milestone) -> Bool { data.unlockedMilestones.contains(m.days) }

    // MARK: Onboarding

    func completeOnboarding(name: String, routine: [CatalogItem], listTemplateIds: Set<String>, notifications: Bool) {
        let today = Day.key(Date())
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        mutate { d in
            d.userName = cleanName
            for item in routine {
                let exists = d.tasks.contains { $0.isRepeating && $0.title == item.title && $0.timeOfDay == item.tod }
                if exists { continue }
                d.tasks.append(PlanTask(title: item.title,
                                        emoji: item.emoji,
                                        color: item.color,
                                        minutes: item.minutes,
                                        timeOfDay: item.tod,
                                        startMinute: item.start,
                                        repeatDays: [1, 2, 3, 4, 5, 6, 7],
                                        startDate: today))
            }
            for template in Catalog.lists where listTemplateIds.contains(template.id) {
                if d.lists.contains(where: { $0.templateId == template.id }) { continue }
                d.lists.append(TodoList(name: template.name, emoji: template.emoji, templateId: template.id))
            }
            d.settings.notifications = notifications
            d.onboarded = true
        }
        saveNow()
        rescheduleNotifications()
    }

    /// Called from the "slide to start my streak" step.
    func startStreak() {
        registerActivity(on: Date())
    }

    func replayOnboarding() {
        mutate { $0.onboarded = false }
    }

    func resetEverything() {
        data = AppData()
        game = nil
        gameGeneration += 1
        pendingTrophy = nil
        saveNow()
        rescheduleNotifications()
    }

    // MARK: Settings & tips

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        mutate { change(&$0.settings) }
        Haptics.enabled = data.settings.haptics
        rescheduleNotifications()
    }

    /// Folds a routine away or opens it, and remembers it for next time.
    func toggleRoutine(_ tod: TimeOfDay) {
        mutate { $0.settings.openRoutines = Routines.toggled($0.settings.openRoutines, tod) }
    }

    func setName(_ name: String) {
        mutate { $0.userName = name.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    func dismissTip(_ id: String) {
        mutate { d in
            if !d.dismissedTips.contains(id) { d.dismissedTips.append(id) }
        }
    }

    // MARK: Notifications

    func refreshNotificationStatus() {
        NotificationManager.shared.status { [weak self] s in self?.notificationStatus = s }
    }

    func rescheduleNotifications() {
        guard !isDemo else { return }
        rescheduleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            NotificationManager.shared.reschedule(self.data)
        }
        rescheduleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    /// Sets reminders straight away and waits until iOS has them (for Background App Refresh).
    @MainActor
    func rescheduleNotificationsNow() async {
        guard !isDemo else { return }
        rescheduleWork?.cancel()
        rescheduleWork = nil
        let snapshot = data
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            NotificationManager.shared.reschedule(snapshot) { done.resume() }
        }
    }
}
