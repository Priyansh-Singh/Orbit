import Foundation

// Plain logic tests, compiled on the Mac CI runner together with the Model files:
// swiftc Orbit/Model/{Models,Catalog,BrainDumpParser,SyncMerge}.swift Tests/LogicTests/main.swift

var passes = 0
var failures = 0

func check(_ condition: Bool, _ name: String) {
    if condition {
        passes += 1
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name)")
    }
}

let day = "2026-12-14"

func task(_ title: String, _ tod: TimeOfDay = .anytime, repeating: Bool = false) -> PlanTask {
    PlanTask(title: title, emoji: "✨", color: 0, minutes: 10, timeOfDay: tod,
             repeatDays: repeating ? [1, 2, 3, 4, 5, 6, 7] : [],
             date: repeating ? nil : day, startDate: day)
}

func titles(_ data: AppData) -> Set<String> { Set(data.tasks.map { $0.title }) }

// MARK: Tasks

do {
    var base = AppData()
    base.tasks = [task("A"), task("B"), task("C")]
    var local = base
    local.tasks.append(task("Local new"))
    local.tasks.removeAll { $0.title == "C" }
    var remote = base
    remote.tasks.append(task("Remote new"))
    remote.tasks.removeAll { $0.title == "B" }
    if let i = remote.tasks.firstIndex(where: { $0.title == "A" }) { remote.tasks[i].minutes = 45 }
    let merged = SyncMerge.merge(base: base, local: local, remote: remote)
    check(titles(merged) == ["A", "Local new", "Remote new"], "adds and deletes from both devices are kept")
    check(merged.tasks.first(where: { $0.title == "A" })?.minutes == 45, "an edit from the other device is kept")
}

do {
    var base = AppData()
    base.tasks = [task("Shared")]
    var local = base
    local.tasks[0].minutes = 20
    var remote = base
    remote.tasks[0].minutes = 30
    check(SyncMerge.merge(base: base, local: local, remote: remote).tasks[0].minutes == 20, "both edited: this device wins")

    var deletedHere = base
    deletedHere.tasks = []
    let keptEdit = SyncMerge.merge(base: base, local: deletedHere, remote: remote)
    check(keptEdit.tasks.first?.minutes == 30, "edit on one device beats delete on the other")
}

// MARK: Day statuses and steps

do {
    var base = AppData()
    let x = task("X"), y = task("Y"), z = task("Z")
    base.tasks = [x, y, z]
    base.status = [day: [z.id.uuidString: .done]]
    var local = base
    local.status[day, default: [:]][x.id.uuidString] = .done
    local.status[day]?[z.id.uuidString] = nil
    var remote = base
    remote.status[day, default: [:]][y.id.uuidString] = .skipped
    let merged = SyncMerge.merge(base: base, local: local, remote: remote)
    check(merged.status[day]?[x.id.uuidString] == .done, "a check-off here is kept")
    check(merged.status[day]?[y.id.uuidString] == .skipped, "a skip there is kept")
    check(merged.status[day]?[z.id.uuidString] == nil, "an un-check here is kept")

    var stepsBase = AppData()
    stepsBase.subtaskDone = ["\(day)|\(x.id.uuidString)": ["s1"]]
    var stepsLocal = stepsBase
    stepsLocal.subtaskDone["\(day)|\(x.id.uuidString)"] = ["s1", "s2"]
    var stepsRemote = stepsBase
    stepsRemote.subtaskDone = [:]
    let steps = SyncMerge.merge(base: stepsBase, local: stepsLocal, remote: stepsRemote)
    check(steps.subtaskDone["\(day)|\(x.id.uuidString)"] == ["s2"], "step checks merge both ways")
}

// MARK: Lists

do {
    var base = AppData()
    var groceries = TodoList(name: "Groceries", emoji: "🛒", templateId: "groceries")
    groceries.items = [TodoItem(title: "Eggs", emoji: "🥚")]
    base.lists.append(groceries)
    var local = base
    local.lists[1].name = "Food shop"
    var remote = base
    remote.lists[1].items.append(TodoItem(title: "Milk", emoji: "🥛"))
    remote.lists[0].items.append(TodoItem(title: "Call bank", emoji: "📞"))
    let merged = SyncMerge.merge(base: base, local: local, remote: remote)
    let shop = merged.lists.first { $0.id == groceries.id }
    check(shop?.name == "Food shop", "a list rename here is kept")
    check(shop?.items.map { $0.title } == ["Eggs", "Milk"], "an item added there lands in the same list")
    check(merged.lists.first(where: { $0.isDefault })?.items.count == 1, "To-do items merge")
}

do {
    // Two fresh installs each have their own To-do list.
    var local = AppData()
    local.lists[0].items = [TodoItem(title: "Here", emoji: "📝")]
    var remote = AppData()
    remote.lists[0].items = [TodoItem(title: "There", emoji: "📝")]
    let merged = SyncMerge.merge(base: nil, local: local, remote: remote)
    check(merged.lists.filter { $0.isDefault }.count == 1, "two To-do lists become one")
    check(Set(merged.lists[0].items.map { $0.title }) == ["Here", "There"], "both To-do lists' items are kept")
}

do {
    // Both devices went through onboarding: same routine, different ids.
    let mine = task("Shower", .morning, repeating: true)
    let theirs = task("Shower", .morning, repeating: true)
    var local = AppData()
    local.tasks = [mine]
    local.status = ["2026-12-13": [mine.id.uuidString: .done]]
    var remote = AppData()
    remote.tasks = [theirs, task("Gym", .evening, repeating: true)]
    remote.status = ["2026-12-12": [theirs.id.uuidString: .skipped]]
    let merged = SyncMerge.merge(base: nil, local: local, remote: remote)
    check(merged.tasks.filter { $0.title == "Shower" }.count == 1, "duplicate routines are combined")
    check(titles(merged).contains("Gym"), "the other device's extra routine is kept")
    check(merged.status["2026-12-12"]?[mine.id.uuidString] == .skipped, "check-offs move to the kept routine")
}

// MARK: Counters, sets and per-device fields

do {
    var base = AppData()
    base.totalCompleted = 10
    base.focusMinutes = [day: 10]
    base.activeDays = ["2026-12-12"]
    base.unlockedMilestones = [1]
    var local = base
    local.totalCompleted = 12
    local.focusMinutes[day] = 25
    local.activeDays.append("2026-12-13")
    local.settings.haptics = false
    local.dismissedTips = ["focus"]
    var remote = base
    remote.totalCompleted = 11
    remote.focusMinutes[day] = 20
    remote.focusMinutes["2026-12-13"] = 15
    remote.activeDays.append(day)
    remote.unlockedMilestones = [1, 3]
    remote.bestStreak = 3
    remote.userName = "Sam"
    let merged = SyncMerge.merge(base: base, local: local, remote: remote)
    check(merged.totalCompleted == 13, "completed counts add up without doubling")
    check(merged.focusMinutes == [day: 35, "2026-12-13": 15], "focus minutes add up per day")
    check(merged.activeDays == ["2026-12-12", "2026-12-13", day], "active days from both devices")
    check(merged.unlockedMilestones == [1, 3] && merged.bestStreak == 3, "trophies and best streak carry over")
    check(merged.userName == "Sam", "a name set on the other device arrives")
    check(!merged.settings.haptics && merged.dismissedTips == ["focus"], "settings stay on this device")
    check(SyncMerge.merge(base: nil, local: local, remote: remote).totalCompleted == 12, "no base: counts don't double")
}

do {
    // Two devices that already agree produce identical files (no endless rewrites).
    var base = AppData()
    base.tasks = [task("One"), task("Two")]
    var a = base
    a.tasks.append(task("From A"))
    var b = base
    b.tasks.append(task("From B"))
    let bMerged = SyncMerge.merge(base: base, local: b, remote: a)
    let aMerged = SyncMerge.merge(base: SyncMerge.shared(a), local: a, remote: SyncMerge.shared(bMerged))
    check(SyncMerge.shared(aMerged) == SyncMerge.shared(bMerged), "devices converge on the same copy")
    let again = SyncMerge.merge(base: SyncMerge.shared(bMerged), local: bMerged, remote: SyncMerge.shared(aMerged))
    check(SyncMerge.shared(again) == SyncMerge.shared(aMerged), "a second round changes nothing")
}

do {
    // The envelope round-trips through JSON.
    var data = AppData()
    data.tasks = [task("Round trip")]
    let envelope = SyncEnvelope(format: SyncMerge.format, updatedAt: Date(), deviceName: "iPhone", data: data)
    let raw = try! JSONEncoder().encode(envelope)
    let decoded = try! JSONDecoder().decode(SyncEnvelope.self, from: raw)
    check(decoded.data == data, "sync file encodes and decodes")
}

// MARK: Brain dump parser

do {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 9))!
    let parsed = BrainDumpParser.parse("call mom tomorrow at 5pm, gym at 6, finish the report asap, buy mac and cheese",
                                       mode: .organize, now: now, calendar: calendar)
    check(parsed.map { $0.title } == ["Call mom", "Gym", "Finish the report", "Buy mac and cheese"], "brain dump splits into tasks")
    check(parsed.first?.dayOffset == 1 && parsed.first?.startMinute == 17 * 60, "\"tomorrow at 5pm\" is understood")
    check(parsed.count > 2 && parsed[1].startMinute == 18 * 60, "\"at 6\" means 6pm")
    check(parsed.count > 2 && parsed[2].priority == .high, "\"asap\" is high priority")
}

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
