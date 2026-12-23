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

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("orbit-data.json")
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
    }

    // MARK: Persistence

    private func mutate(_ change: (inout AppData) -> Void) {
        change(&data)
        changeCount += 1
        scheduleSave()
        onLocalChange?()
    }

    /// Replaces the data with a copy merged from the sync folder.
    func applySynced(_ newData: AppData) {
        data = newData
        Haptics.enabled = data.settings.haptics
        scheduleSave()
        rescheduleNotifications()
    }

    /// In-memory store for the sync self-test. Never touches the real data file.
    init(testData: AppData) {
        fileURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("orbit-test-\(UUID().uuidString).json")
        isDemo = true
        data = testData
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
        Streaks.current(active: Set(data.activeDays), today: Date(), gentle: data.settings.gentleStreaks)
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

    func add(_ task: PlanTask) {
        mutate { $0.tasks.append(task) }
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
            }
        } else {
            mutate { d in
                if let i = d.tasks.firstIndex(where: { $0.id == task.id }) {
                    d.tasks[i].date = target
                    d.tasks[i].order = nil
                }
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
        mutate { d in
            if let i = d.tasks.firstIndex(where: { $0.id == task.id }) { d.tasks[i].excludedDates.append(key) }
            d.tasks.append(copy)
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
        mutate { d in
            d.tasks = d.tasks.map { ids.contains($0.id) ? Leftovers.carried($0, to: key) : $0 }
        }
        rescheduleNotifications()
    }

    var tags: [String] { Tags.all(in: data) }

    /// Takes a task off this day and puts it on a list. A routine only leaves this day.
    func moveToList(_ task: PlanTask, from date: Date, list listId: UUID) {
        guard data.lists.contains(where: { $0.id == listId }) else { return }
        addItem(TodoItem(from: task), to: listId)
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

    func addItem(_ item: TodoItem, to listId: UUID) {
        mutate { d in
            if let i = d.lists.firstIndex(where: { $0.id == listId }) { d.lists[i].items.append(item) }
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
        updateItem(itemId, in: listId) { item in
            item.done.toggle()
            item.doneAt = item.done ? Date() : nil
            becameDone = item.done
        }
        mutate { d in
            d.totalCompleted = max(0, d.totalCompleted + (becameDone ? 1 : -1))
        }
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
        add(item.planned(on: Day.key(Date()), color: Pastel.allCases.randomElement()?.rawValue ?? 0))
    }

    // MARK: Mood

    func mood(on date: Date) -> MoodEntry? { data.moods[Day.key(date)] }

    func setMood(_ entry: MoodEntry, on date: Date) {
        mutate { $0.moods[Day.key(date)] = entry }
        registerActivity(on: date)
    }

    // MARK: Focus

    func addFocus(minutes: Int, on date: Date = Date()) {
        guard minutes > 0 else { return }
        let key = Day.key(date)
        mutate { $0.focusMinutes[key, default: 0] += minutes }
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
