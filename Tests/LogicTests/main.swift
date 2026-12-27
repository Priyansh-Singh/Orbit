import Foundation

// Plain logic tests, compiled on the Mac CI runner together with the Model files:
// swiftc Orbit/Model/{Models,Catalog,Arrange,BrainDumpParser,SyncMerge,SyncV2,SyncStorage,Gemini,GameView,GameRules}.swift Orbit/App/{FakeGitHub,FakeGemini}.swift Tests/LogicTests/main.swift
// They run from the top of the repository, where the game's rules are read from.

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

// MARK: Sync format 2 (docs/sync-v2.md)

func second(_ n: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + n) }

func roundTrip(_ file: SyncDeviceFile) -> SyncDeviceFile {
    let raw = try! SyncCoding.encoder(pretty: true).encode(file)
    return try! SyncCoding.decoder().decode(SyncDeviceFile.self, from: raw)
}

/// A device in these tests: its data, what it keeps for itself, and the file it would write.
struct TestDevice {
    var data: AppData
    var state: SyncLocalState
    let name: String

    init(_ id: String, data: AppData = AppData()) {
        self.data = data
        state = SyncLocalState(deviceId: id)
        name = id
    }

    var file: SyncDeviceFile { roundTrip(SyncV2.ownFile(state, deviceName: name, now: second(0))) }

    mutating func sync(seeing others: [SyncDeviceFile], at time: Date) {
        data = SyncV2.cycle(local: data, state: &state, others: others, now: time)
        // Saved and read back, as the app does between launches.
        let raw = try! SyncCoding.encoder().encode(state)
        state = try! SyncCoding.decoder().decode(SyncLocalState.self, from: raw)
    }

    mutating func connect(_ choice: SyncConnectChoice, to others: [SyncDeviceFile], at time: Date) {
        data = SyncV2.connect(choice, local: data, state: &state, others: others, now: time)
        sync(seeing: others, at: time)
    }
}

/// A has some data and syncs first; B joins with the folder's copy.
func pair(_ start: AppData) -> (TestDevice, TestDevice) {
    var onboarded = start
    onboarded.onboarded = true
    var a = TestDevice("aaaa", data: onboarded)
    a.sync(seeing: [], at: second(0))
    var b = TestDevice("bbbb")
    b.connect(.useFolderCopy, to: [a.file], at: second(1))
    return (a, b)
}

func has(_ data: AppData, _ id: UUID) -> Bool { data.tasks.first(where: { $0.id == id }) != nil }

do {
    // Version 1: a device that saves from an out-of-date copy deletes the other device's new task.
    var start = AppData()
    start.tasks = [task("Old")]
    var aLocal = start
    aLocal.tasks.append(task("Added on A"))
    let folderAfterA = SyncMerge.merge(base: start, local: aLocal, remote: start)
    var bLocal = start
    bLocal.tasks.append(task("Added on B"))
    let folderAfterB = SyncMerge.merge(base: start, local: bLocal, remote: start)
    let aLater = SyncMerge.merge(base: SyncMerge.shared(folderAfterA), local: folderAfterA, remote: SyncMerge.shared(folderAfterB))
    check(!titles(aLater).contains("Added on A"), "version 1 bug reproduced: a stale save deletes a task")
}

do {
    // The same thing in version 2: nothing is lost.
    var start = AppData()
    start.tasks = [task("Old")]
    var (a, b) = pair(start)
    let aBefore = a.file
    a.data.tasks.append(task("Added on A"))
    a.sync(seeing: [b.file], at: second(2))
    b.data.tasks.append(task("Added on B"))
    b.sync(seeing: [aBefore], at: second(3))
    a.sync(seeing: [b.file], at: second(4))
    b.sync(seeing: [a.file], at: second(5))
    check(titles(a.data) == ["Old", "Added on A", "Added on B"], "v2: A keeps every task after a stale save")
    check(titles(b.data) == ["Old", "Added on A", "Added on B"], "v2: B keeps every task after a stale save")
    check(SyncMerge.shared(a.data) == SyncMerge.shared(b.data), "v2: both devices end up identical")
    let ownBefore = a.state.own
    a.sync(seeing: [b.file], at: second(6))
    check(a.state.own == ownBefore, "v2: a round with no changes adds nothing to the device file")
}

do {
    let shared = task("Shared")
    var start = AppData()
    start.tasks = [shared]
    var (a, b) = pair(start)
    let aOld = a.file
    let bOld = b.file
    // B edits it; A, not having seen that edit, deletes it a moment later.
    if let i = b.data.tasks.firstIndex(where: { $0.id == shared.id }) { b.data.tasks[i].minutes = 45 }
    b.sync(seeing: [aOld], at: second(2))
    a.data.tasks.removeAll { $0.id == shared.id }
    a.sync(seeing: [bOld], at: second(3))
    a.sync(seeing: [b.file], at: second(4))
    b.sync(seeing: [a.file], at: second(5))
    check(a.data.tasks.first(where: { $0.id == shared.id })?.minutes == 45, "v2: an edit beats a deletion that didn't see it (A)")
    check(b.data.tasks.first(where: { $0.id == shared.id })?.minutes == 45, "v2: an edit beats a deletion that didn't see it (B)")
    // Now A deletes it again, having seen the edit: the deletion wins.
    a.data.tasks.removeAll { $0.id == shared.id }
    a.sync(seeing: [b.file], at: second(6))
    b.sync(seeing: [a.file], at: second(7))
    check(!has(a.data, shared.id) && !has(b.data, shared.id), "v2: a deletion that saw the edit wins")
}

do {
    let gym = task("Gym")
    var start = AppData()
    start.tasks = [gym]
    var (a, b) = pair(start)
    a.data.status[day, default: [:]][gym.id.uuidString] = .done
    a.sync(seeing: [b.file], at: second(2))
    b.sync(seeing: [a.file], at: second(3))
    check(b.data.status[day]?[gym.id.uuidString] == .done, "v2: a tick reaches the other device")
    b.data.status[day]?[gym.id.uuidString] = nil
    b.sync(seeing: [a.file], at: second(4))
    a.sync(seeing: [b.file], at: second(5))
    check(a.data.status[day]?[gym.id.uuidString] == nil, "v2: an untick reaches the other device")
}

do {
    var (a, b) = pair(AppData())
    a.data.totalCompleted += 2
    a.data.focusMinutes[day] = 20
    a.sync(seeing: [b.file], at: second(2))
    b.data.totalCompleted += 3
    b.data.focusMinutes[day] = 15
    b.sync(seeing: [a.file], at: second(3))
    a.sync(seeing: [b.file], at: second(4))
    check(a.data.totalCompleted == 5 && b.data.totalCompleted == 5, "v2: completed counts from both devices add up")
    check(a.data.focusMinutes[day] == 35 && b.data.focusMinutes[day] == 35, "v2: focus minutes from both devices add up")
    b.data.totalCompleted -= 1
    b.sync(seeing: [a.file], at: second(5))
    a.sync(seeing: [b.file], at: second(6))
    check(a.data.totalCompleted == 4 && b.data.totalCompleted == 4, "v2: an untick on one device takes one off everywhere")
}

do {
    // Two fresh installs each have their own To-do list.
    var a = TestDevice("aaaa")
    a.data.lists[0].items = [TodoItem(title: "Milk", emoji: "🥛")]
    a.sync(seeing: [], at: second(0))
    var b = TestDevice("bbbb")
    b.data.lists[0].items = [TodoItem(title: "Eggs", emoji: "🥚")]
    b.connect(.mergeBoth, to: [a.file], at: second(1))
    a.sync(seeing: [b.file], at: second(2))
    for (name, device) in [("A", a), ("B", b)] {
        let lists = device.data.lists.filter { $0.isDefault }
        check(lists.count == 1, "v2: \(name) has one To-do list")
        check(Set(lists.first?.items.map { $0.title } ?? []) == ["Milk", "Eggs"], "v2: \(name) keeps both devices' To-do items")
    }
    if let i = b.data.lists.firstIndex(where: { $0.isDefault }) { b.data.lists[i].items.removeAll { $0.title == "Milk" } }
    b.sync(seeing: [a.file], at: second(3))
    a.sync(seeing: [b.file], at: second(4))
    check(a.data.lists.first(where: { $0.isDefault })?.items.map { $0.title } == ["Eggs"], "v2: a deleted item is gone on the other device")
}

do {
    // Two devices that both used Orbit 1 move over to version 2.
    var shared = AppData()
    shared.tasks = [task("From v1")]
    shared.totalCompleted = 10
    shared.focusMinutes = [day: 30]
    let envelope = SyncEnvelope(format: 1, updatedAt: second(0), deviceName: "Old iPhone", data: shared)
    let legacy = roundTrip(SyncV2.legacyFile(envelope))
    var aLocal = shared
    aLocal.totalCompleted = 11
    var a = TestDevice("aaaa")
    a.data = SyncV2.upgrade(local: aLocal, base: shared, envelope: envelope, state: &a.state, now: second(1))
    a.sync(seeing: [legacy], at: second(1))
    check(a.state.own.keys.allSatisfy { $0.hasPrefix("count/") }, "v2 upgrade: only real changes become this device's records")
    var bLocal = shared
    bLocal.totalCompleted = 12
    var b = TestDevice("bbbb")
    b.data = SyncV2.upgrade(local: bLocal, base: shared, envelope: envelope, state: &b.state, now: second(2))
    b.sync(seeing: [legacy, a.file], at: second(2))
    a.sync(seeing: [legacy, b.file], at: second(3))
    check(a.data.totalCompleted == 13 && b.data.totalCompleted == 13, "v2 upgrade: completed counts aren't doubled")
    check(a.data.focusMinutes[day] == 30 && b.data.focusMinutes[day] == 30, "v2 upgrade: focus minutes aren't doubled")
    check(titles(a.data) == ["From v1"] && titles(b.data) == ["From v1"], "v2 upgrade: version 1 tasks carry over")
}

do {
    var a = TestDevice("aaaa")
    a.data.tasks = [task("Only on A")]
    a.data.totalCompleted = 5
    a.sync(seeing: [], at: second(0))
    var b = TestDevice("bbbb")
    b.data.tasks = [task("Only on B")]
    b.data.totalCompleted = 2
    b.connect(.keepThisDevice, to: [a.file], at: second(1))
    a.sync(seeing: [b.file], at: second(2))
    check(titles(a.data) == ["Only on B"] && titles(b.data) == ["Only on B"], "v2: keep only this device's data replaces the folder")
    check(a.data.totalCompleted == 2 && b.data.totalCompleted == 2, "v2: keep only this device's data keeps its counts")
}

do {
    var data = AppData()
    let t = task("Round trip")
    data.tasks = [t]
    data.status = [day: [t.id.uuidString: .done]]
    var device = TestDevice("aaaa", data: data)
    device.sync(seeing: [], at: second(0))
    let file = device.file
    check(file.format == 2 && file.records["task/" + t.id.uuidString] != nil, "v2: tasks are saved by id")
    check(file.records["status/\(day)|\(t.id.uuidString)"]?.value == .string("done"), "v2: ticks are saved per day")
    let raw = String(data: try! SyncCoding.encoder().encode(file), encoding: .utf8) ?? ""
    check(raw.contains("\"at\":\"2027-01-15T08:00:00.000Z\""), "v2: times are ISO 8601 with milliseconds")
    let back = SyncV2.view([file], template: AppData()).data
    check(back.tasks.map { $0.id } == [t.id] && back.tasks.first?.title == t.title && back.tasks.first?.minutes == t.minutes, "v2: a task reads back the same")
    check(back.status == data.status, "v2: ticks read back the same")
}

// MARK: GitHub storage (a fake GitHub; docs/sync-v2.md, "Storage")

func tempPaths(_ tag: String) -> SyncPaths {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("orbit-logic-\(tag)-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return SyncPaths(base: dir.appendingPathComponent("base.json"), state: dir.appendingPathComponent("state.json"))
}

func gitHubError(_ work: () throws -> Void) -> GitHubError? {
    do {
        try work()
        return nil
    } catch {
        return error as? GitHubError
    }
}

do {
    let mine = GitHubTarget(owner: "me", repo: "orbit-data")
    check(GitHubTarget.parse("me/orbit-data") == mine, "github: owner/repo is understood")
    check(GitHubTarget.parse(" https://github.com/me/orbit-data.git ") == mine, "github: a pasted link is understood")
    check(GitHubTarget.parse("github.com/me/orbit-data/") == mine, "github: a link without https is understood")
    check(GitHubTarget.parse("orbit-data") == nil && GitHubTarget.parse("me/orbit data") == nil, "github: a bare or spaced name is refused")
}

do {
    let server = FakeGitHub.start()
    let session = FakeGitHub.session()
    let wrongToken = GitHubStorage(target: FakeGitHub.target(), token: "wrong", session: session)
    check(gitHubError { try wrongToken.check() } == .badToken, "github: a wrong token is reported")
    let missing = GitHubStorage(target: GitHubTarget(owner: "me", repo: "nope"), token: FakeGitHub.token, session: session)
    check(gitHubError { try missing.check() } == .noRepo("me/nope"), "github: a repository the token can't see is reported")

    let storage = GitHubStorage(target: FakeGitHub.target(), token: FakeGitHub.token, session: session)
    check(gitHubError { try storage.check() } == nil, "github: the repository is found")
    check((try? storage.list())?.isEmpty == true, "github: an empty repository lists nothing")
    check(gitHubError { try storage.write("Orbit-x.json", data: Data("one".utf8), message: "test") } == nil
          && server.text("Orbit-x.json") == "one", "github: a file can be created in an empty repository")
    let entries = (try? storage.list()) ?? []
    check(entries.map { $0.name } == ["Orbit-x.json"] && (try? storage.read(entries[0])) == Data("one".utf8), "github: the file lists and reads back")

    let signature = try? storage.signature(fresh: true)
    let quietBefore = server.notModified
    check(signature != nil && (try? storage.signature(fresh: true)) == signature && server.notModified == quietBefore + 1,
          "github: an unchanged repository answers not modified")

    check(gitHubError { try storage.write("Orbit-x.json", data: Data("two".utf8), message: "test") } == nil
          && server.text("Orbit-x.json") == "two", "github: a file is replaced using its SHA")
    server.conflictNextWrite = true
    check(gitHubError { try storage.write("Orbit-x.json", data: Data("three".utf8), message: "test") } == nil
          && server.text("Orbit-x.json") == "three", "github: a save that hits a conflict looks again and succeeds")

    let other = GitHubStorage(target: FakeGitHub.target(), token: FakeGitHub.token, session: session)
    check((try? other.signature(fresh: true)) != signature, "github: another device notices the change")

    server.rateLimitNext = true
    let limited = gitHubError { _ = try storage.signature(fresh: true) }
    if case .rateLimited(let until)? = limited {
        check(until > Date(), "github: a rate limit says when to try again")
    } else {
        check(false, "github: a rate limit says when to try again")
    }
}

do {
    let server = FakeGitHub.start()
    server.put("README.md", "# orbit-data")
    let session = FakeGitHub.session()
    var start = AppData()
    start.onboarded = true
    start.userName = "Priyansh"
    start.tasks = [task("Old"), task("Gym")]
    let phone = SyncDeviceInfo(id: "aaaa", name: "iPhone", app: "Orbit for iPhone")
    let pc = SyncDeviceInfo(id: "bbbb", name: "PC", app: "Orbit for Windows")
    let phonePaths = tempPaths("phone")
    let pcPaths = tempPaths("pc")
    let phoneRepo = GitHubStorage(target: FakeGitHub.target(), token: FakeGitHub.token, session: session)
    let pcRepo = GitHubStorage(target: FakeGitHub.target(), token: FakeGitHub.token, session: session)

    var a = (try? SyncRunner.cycle(storage: phoneRepo, local: start, choice: .keepThisDevice, device: phone, paths: phonePaths, now: second(0)))?.merged ?? AppData()
    check(server.names() == ["Orbit-aaaa.json", "README.md"], "github: the first device saves its own file next to the README")
    let found = try? SyncRunner.snapshot(pcRepo, deviceId: pc.id, template: AppData())
    check(found?.deviceName == "iPhone" && found?.data.tasks.count == 2, "github: a new device sees what the first one saved")

    var b = (try? SyncRunner.cycle(storage: pcRepo, local: AppData(), choice: .useFolderCopy, device: pc, paths: pcPaths, now: second(1)))?.merged ?? AppData()
    check(titles(b) == ["Old", "Gym"] && b.onboarded && b.userName == "Priyansh", "github: the new device restores everything")

    a.tasks.append(task("From A"))
    b.tasks.removeAll { $0.title == "Gym" }
    b.tasks.append(task("From B"))
    a = (try? SyncRunner.cycle(storage: phoneRepo, local: a, choice: nil, device: phone, paths: phonePaths, now: second(10)))?.merged ?? a
    b = (try? SyncRunner.cycle(storage: pcRepo, local: b, choice: nil, device: pc, paths: pcPaths, now: second(11)))?.merged ?? b
    a = (try? SyncRunner.cycle(storage: phoneRepo, local: a, choice: nil, device: phone, paths: phonePaths, now: second(12)))?.merged ?? a
    check(titles(a) == ["Old", "From A", "From B"] && titles(b) == titles(a), "github: edits from both devices meet, and the deletion sticks")
    check(SyncMerge.shared(a) == SyncMerge.shared(b), "github: both devices end up identical")

    let writes = server.writes
    let reads = server.blobReads
    let quiet = try? SyncRunner.cycle(storage: phoneRepo, local: a, choice: nil, device: phone, paths: phonePaths, now: second(20))
    check(quiet?.wrote == false && server.writes == writes, "github: a sync with nothing new makes no commit")
    check(server.blobReads == reads, "github: files that didn't change aren't downloaded again")
    check(!server.commitMessages.isEmpty && server.commitMessages.allSatisfy { $0.hasPrefix("Orbit: saved from ") }, "github: each commit says which device saved")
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

// MARK: Routines

do {
    func repeating(_ title: String, _ days: [Int], _ tod: TimeOfDay = .morning) -> PlanTask {
        PlanTask(title: title, emoji: "✨", color: 0, minutes: 10, timeOfDay: tod, repeatDays: days, startDate: day)
    }
    let daily = [1, 2, 3, 4, 5, 6, 7]
    let wake = repeating("Wake up", daily), gym = repeating("Gym", [2, 5]), meeting = repeating("Monday meeting", [2])
    let dentist = task("Dentist", .morning)
    let split = Routines.split([wake, meeting, gym, dentist])
    check(split.routine == [wake, gym] && split.rest == [meeting, dentist], "repeating tasks fold, weekly and one-off ones don't")
    check(Routines.split([wake, dentist]).routine.isEmpty && Routines.split([wake, dentist]).rest.count == 2, "one repeating task stays as itself")
    check(!Routines.isRoutine(repeating("Odd", [2, 2])), "the same day twice is one day")

    let three = [wake, repeating("Shower", daily), repeating("Breakfast", daily)]
    func line(_ states: [TaskStatus?], upNext: UUID? = nil) -> String {
        Routines.progress(three, upNext: upNext) { t in states[three.firstIndex(of: t)!] }.line
    }
    check(line([nil, nil, nil]) == "3 tasks · Next: Wake up", "a fresh routine says what's first")
    check(line([nil, nil, nil], upNext: three[2].id) == "3 tasks · Next: Breakfast", "the task that is up next wins")
    check(line([.done, nil, nil]) == "1 of 3 done · Next: Shower", "a started routine counts")
    check(line([.skipped, nil, nil]) == "0 of 3 done · Next: Shower", "skipping moves on to the next task")
    check(line([.done, .done, .done]) == "All 3 done", "a finished routine says so")
    check(line([.done, .skipped, .done]) == "2 done · 1 skipped", "finished with a skip")

    // What's finished moves to the end of the day.
    let post = task("Post letter", .morning), call = task("Call mum", .anytime), read = task("Read", .evening)
    let all = [call] + three + [post, read]
    func ended(_ states: [UUID: TaskStatus], grouping: Bool = true, held: [PlanTask] = []) -> (parts: [Routines.Part], done: Routines.Done) {
        Routines.day(all, grouping: grouping, held: Set(held.map { $0.id.uuidString })) { states[$0.id] }
    }
    func here(_ parts: [Routines.Part]) -> [[String]] { parts.map { ($0.routineHere + $0.rest).map { $0.title } } }
    let fresh = ended([:])
    check(here(fresh.parts) == [["Call mum"], ["Wake up", "Shower", "Breakfast", "Post letter"], [], ["Read"]] && fresh.done.isEmpty, "done: nothing moves before it's ticked")
    let some: [UUID: TaskStatus] = [wake.id: .done, post.id: .done, read.id: .skipped]
    let mixed = ended(some)
    check(here(mixed.parts) == [["Call mum"], ["Shower", "Breakfast"], [], []] && mixed.parts.map { $0.left } == [1, 2, 0, 0], "done: finished and skipped tasks leave their part of the day")
    check(mixed.done.tasks == [post, read] && mixed.done.routines.map { $0.tasks } == [[wake]] && mixed.done.routines.first?.total == 3, "done: a routine's finished tasks stay together")
    check(mixed.done.title == "Done (2) · 1 skipped" && ended([read.id: .skipped]).done.title == "Skipped (1)", "done: the title counts them")
    check(mixed.parts[1].routine.count == 3, "done: the routine still knows all of its tasks")
    let waiting = ended(some, held: [post])
    check(here(waiting.parts)[1] == ["Shower", "Breakfast", "Post letter"] && waiting.parts[1].left == 2 && waiting.done.title == "Done (1) · 1 skipped", "done: a task that was just ticked waits, but no longer counts as left")
    check(ended(some, grouping: false).done.tasks == [wake, post, read], "done: without folded routines everything is on its own")

    func item(_ title: String, _ day: Int?, _ hour: Int = 9, done: Bool = true) -> TodoItem {
        TodoItem(title: title, emoji: "✨", done: done, doneAt: day.flatMap { Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: $0, hour: hour)) })
    }
    let doneDays = TodoList.doneDays([item("a", 20), item("open", nil, done: false), item("b", 22, 8), item("c", 22, 23), item("old", nil)])
    check(doneDays.map { $0.key } == ["2026-12-22", "2026-12-20", ""] && doneDays.first?.items.map { $0.title } == ["c", "b"], "done: to-dos are sorted by the day they were finished")
    check(doneDays.last?.title == "Earlier", "done: items without a time come last")

    let both = Routines.toggled(Routines.toggled("", .morning), .evening)
    check(Routines.isOpen(both, .morning) && Routines.isOpen(both, .evening) && !Routines.isOpen(both, .afternoon), "open routines are remembered")
    check(Routines.toggled(both, .morning) == "evening", "a routine folds away again")

    let old = try? JSONDecoder().decode(AppSettings.self, from: Data(#"{"showCompleted":false}"#.utf8))
    check(old?.showCompleted == false && old?.groupRoutines == true && old?.openRoutines == "", "settings from an older Orbit still load")
    check(Milestone.reached([]) == nil && Milestone.reached([1, 3, 7])?.name == "Moonrise", "the furthest milestone sets the colour")
}

// MARK: List items with a length, steps and notes

do {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    func fields(_ item: TodoItem) -> Set<String> {
        let object = (try? JSONSerialization.jsonObject(with: encoder.encode(item))) as? [String: Any]
        return Set((object ?? [:]).keys)
    }
    let plain = TodoItem(title: "Milk", emoji: "🥛")
    check(fields(plain) == ["id", "title", "emoji", "priority", "done", "createdAt"], "a plain item is saved exactly as before, so nothing looks changed after an update")

    var task = PlanTask(title: "Tax return", emoji: "🧾", color: 3, minutes: 45, timeOfDay: .morning, startMinute: 540, date: day, startDate: day, notes: "Password is in the safe")
    task.subtasks = [Subtask(title: "Find the forms"), Subtask(title: "Fill them in")]
    let item = TodoItem(from: task)
    check(item.minutes == 45 && item.notes == task.notes && item.subtasks == task.subtasks && item.id != task.id, "moving a task to a list keeps its length, notes and steps")
    let back = item.planned(on: "2026-12-24", color: 2)
    check(back.minutes == 45 && back.notes == task.notes && back.subtasks == task.subtasks && back.date == "2026-12-24" && !back.isRepeating, "and they come back with it")
    check((try? JSONDecoder().decode(TodoItem.self, from: encoder.encode(item))) == item, "the extras survive saving")
    check(plain.planned(on: day, color: 0).minutes == EmojiGuesser.minutes(for: "Milk"), "an item without a length gets a guess")

    var listed = AppData()
    listed.lists = [TodoList(name: "To-do", emoji: "✅", isDefault: true, items: [plain, item])]
    let rebuilt = SyncV2.materialize(values: SyncV2.flatten(listed), counters: SyncCounters(), template: AppData()).lists.first?.items ?? []
    check(rebuilt.map { $0.minutes } == [nil, 45] && rebuilt.last?.notes == item.notes && rebuilt.last?.subtasks == item.subtasks, "the extras sync")

    check(Day.longDuration(1) == "1 minute" && Day.longDuration(15) == "15 minutes" && Day.longDuration(60) == "1 hour" && Day.longDuration(150) == "2 hours 30 minutes", "lengths read as words")
    task.repeatDays = [2, 3, 4, 5, 6]
    check(task.repeatSentence == "Every weekday", "a weekday routine says so")
    task.repeatDays = [2]
    check(task.repeatSentence == "Every \(Calendar.current.weekdaySymbols[1])", "a weekly task names its day")
}

// MARK: Gemini

final class Box<T> { var value: Result<T, Error>? }

/// Waits for asynchronous work, so the tests can stay a plain list.
func settle<T>(_ work: @escaping () async throws -> T) -> Result<T, Error> {
    let box = Box<T>()
    let done = DispatchSemaphore(value: 0)
    Task.detached {
        do { box.value = .success(try await work()) } catch { box.value = .failure(error) }
        done.signal()
    }
    done.wait()
    return box.value!
}

func trouble<T>(_ result: Result<T, Error>) -> GeminiError? {
    if case .failure(let error) = result { return error as? GeminiError }
    return nil
}

do {
    let gemini = GeminiClient(key: FakeGemini.key, session: FakeGemini.session())
    let cal = Calendar(identifier: .gregorian)
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 14, minute: 7))!
    let models = GeminiClient.models

    check(trouble(settle { try await gemini.check() }) == nil, "Gemini: a good key passes")
    check(trouble(settle { try await GeminiClient(key: "wrong", session: FakeGemini.session()).check() }) == .badKey, "Gemini: a wrong key doesn't")

    FakeGemini.says = """
    {"tasks":[
    {"title":" Finish   the report ","emoji":"📄","date":"2026-12-22","time":null,"part":"anytime","minutes":60,"priority":"high","steps":["Open the file",{"title":"open the file","minutes":3},{"title":"Write one line","minutes":900},{"title":"Send it","minutes":"x"},""],"tags":["work","#Deep  focus","Work","third"]},
    {"title":"Gym","emoji":"not an emoji","date":"2026-12-22","time":"18:00","part":"morning","minutes":45,"priority":"none","steps":[]},
    {"title":"Do laundry","emoji":"🧺","date":"2026-12-22","time":null,"part":"evening","minutes":9000,"priority":"odd","steps":[]},
    {"title":"Pay rent","emoji":"💳","date":"2027-01-02","time":"25:99","part":"anytime","minutes":5,"priority":"medium","steps":[]},
    {"title":"Old thing","emoji":"🕰️","date":"2020-01-01","time":null,"part":"anytime","minutes":5,"priority":"low","steps":[]},
    {"title":"","emoji":"🌀","date":"2026-12-22","time":null,"part":"anytime","minutes":5,"priority":"low","steps":[]}
    ]}
    """
    let organized = (try? settle { try await gemini.plan("a mess", mode: .organize, now: now, calendar: cal) }.get()) ?? []
    check(organized.map { $0.title } == ["Finish the report", "Gym", "Do laundry", "Pay rent", "Old thing"], "Gemini: titles are tidied and empty ones dropped")
    check(organized.first?.steps == [PlannedStep(title: "Open the file"), PlannedStep(title: "Write one line", minutes: 60), PlannedStep(title: "Send it")] && organized.first?.priority == .high, "Gemini: steps without doubles")
    check(organized.dropFirst().first.map { $0.startMinute == 1080 && $0.timeOfDay == .evening && $0.emoji == EmojiGuesser.emoji(for: "Gym") } ?? false, "Gemini: a time decides the part of the day, and a bad emoji is replaced")
    check(organized.map { $0.dayOffset } == [0, 0, 0, 11, 0], "Gemini: dates become days from today, never in the past")
    check(organized[2].minutes == 600 && organized[2].priority == Priority.none && organized[3].startMinute == nil, "Gemini: odd values are kept within reason")

    let planned = (try? settle { try await gemini.plan("a mess", mode: .planDay, now: now, calendar: cal) }.get()) ?? []
    check(planned.map { $0.title } == ["Finish the report", "Old thing", "Gym", "Do laundry", "Pay rent"], "Gemini: a day plan is in order")
    check(planned.first?.startMinute == 14 * 60 + 15 && planned[3].startMinute == nil, "Gemini: free tasks get a slot from now on, evening ones stay in the evening")

    FakeGemini.reset()
    let instructions = GeminiClient.planInstructions(mode: .planDay, now: now, calendar: cal)
    check(instructions.contains("14:07 on Tuesday 2026-12-22") && instructions.contains("Wednesday 2026-12-23"), "Gemini: it's told what day it is")
    _ = settle { try await gemini.plan("call mom", mode: .organize, now: now, calendar: cal) }
    let sent = FakeGemini.asked.last?.body
    let config = sent?["generationConfig"] as? [String: Any]
    check(FakeGemini.asked.map { $0.model } == [models[0]] && config?["responseMimeType"] as? String == "application/json" && config?["responseJsonSchema"] != nil, "Gemini: asks the first model for structured JSON")
    check(((sent?["contents"] as? [[String: Any]])?.first?["parts"] as? [[String: Any]])?.first?["text"] as? String == "call mom", "Gemini: only what was written is sent")
    check(organized.first?.tags == ["work", "deep focus"] && organized.last?.tags == [], "Gemini: tags are cleaned, two at most")

    FakeGemini.reset()
    let tagged = (try? settle { try await gemini.plan("a trip", mode: .organize, tags: ["Travel", "Work"], now: now, calendar: cal) }.get()) ?? []
    let told = ((FakeGemini.asked.last?.body["systemInstruction"] as? [String: Any])?["parts"] as? [[String: Any]])?.first?["text"] as? String ?? ""
    check(told.contains("Use these when you can: \"Travel\", \"Work\".") && instructions.contains("at most one broad one"), "Gemini: it's offered the tags already in use")
    check(tagged.map { $0.tags } == [["Travel"], ["Travel"], ["family"], []], "Gemini: a tag in use keeps the way it's written")

    FakeGemini.reset()
    _ = settle { try await gemini.plan("  ", mode: .organize, photo: Data([1, 2, 3]), now: now, calendar: cal) }
    let shown = (FakeGemini.asked.last?.body["contents"] as? [[String: Any]])?.first?["parts"] as? [[String: Any]] ?? []
    let picture = shown.last?["inlineData"] as? [String: Any]
    check(shown.count == 2 && shown[0]["text"] as? String == "Everything is in the photo." && picture?["mimeType"] as? String == "image/jpeg" && picture?["data"] as? String == "AQID", "Gemini: a photo goes along")
    check(GeminiClient.planInstructions(mode: .organize, now: now, calendar: cal, photo: true).contains("There is a photo too.") && !instructions.contains("photo"), "Gemini: it's told about the photo only when there is one")

    FakeGemini.reset()
    FakeGemini.script = [429, 503]
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == nil && FakeGemini.asked.map { $0.model } == models, "Gemini: a used-up or busy model is followed by the next")
    FakeGemini.reset()
    FakeGemini.script = [503, 429, 503]
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == .limit, "Gemini: says when the free requests are used up")
    FakeGemini.reset()
    FakeGemini.script = [412]
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == .notAllowed && FakeGemini.asked.count == 1, "Gemini: a key without free use stops there")
    FakeGemini.reset()
    FakeGemini.script = [400]
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == nil && FakeGemini.asked.map { $0.model } == [models[0], models[0]], "Gemini: a setting it doesn't take is left out the second time")
    check((FakeGemini.asked.last?.body["generationConfig"] as? [String: Any])?.keys.sorted() == ["responseMimeType"], "Gemini: the second request is the plain one")
    FakeGemini.reset()
    FakeGemini.retired = Set(models)
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == nil && FakeGemini.asked.last?.model == "gemini-9.1-flash", "Gemini: finds a newer model when these are retired")
    FakeGemini.reset()
    FakeGemini.says = "Sorry, I can't help with that."
    check(trouble(settle { try await gemini.plan("call mom", mode: .organize) }) == .badReply, "Gemini: an answer that isn't a plan is refused")
    FakeGemini.says = #"{"tasks":[]}"#
    check(trouble(settle { try await gemini.plan("hello", mode: .organize) }) == .badReply, "Gemini: so is an empty one")

    FakeGemini.reset()
    let steps = (try? settle { try await gemini.steps(for: "Call the dentist", minutes: 10, existing: ["open your notes app"]) }.get()) ?? []
    check(steps == [PlannedStep(title: "Write down three questions", minutes: 3), PlannedStep(title: "Find the clinic's number", minutes: 2), PlannedStep(title: "Press call", minutes: 5)], "Gemini: suggests steps, without ones the task has")
}

check(BrainDumpParser.tidy(photoLines: ["- Buy milk", "□ Call the bank", "O Water plants", "[ ] Post letter", "☑ Old thing", "[x] Done", "✓ Also done", "2. Pay rent", "On time", "-", "  "])
    == ["Buy milk", "Call the bank", "Water plants", "Post letter", "2. Pay rent", "On time"], "photo: bullets and ticked lines go")

// MARK: Calendars and reminders (the first half as in tests/calendar.test.ts in the Windows app)

do {
    let cal = Calendar.current
    func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: title, title: title, allDay: allDay, start: start, end: end)
    }
    let night = event("Party", at(12, 31, 22), at(1, 1, 2, year: 2027))
    let eve = DayEvent.on(at(12, 31), from: [night]), newYear = DayEvent.on(at(1, 1, year: 2027), from: [night])
    check(eve.first?.startMinute == 1320 && eve.first?.minutes == 120 && eve.first?.timeOfDay == .evening, "calendar: an event past midnight stops at the end of its first day")
    check(newYear.first?.startMinute == 0 && newYear.first?.minutes == 120 && newYear.first?.timeOfDay == .morning, "calendar: and goes on the next morning")
    check(DayEvent.on(at(1, 2, year: 2027), from: [night]).isEmpty, "calendar: and no further")
    check(DayEvent.on(at(1, 1, year: 2027), from: [event("a", at(12, 31, 22), at(1, 1, year: 2027))]).isEmpty, "calendar: ending at midnight leaves the next day alone")
    check(DayEvent.on(at(12, 31), from: [event("a", at(12, 31), at(12, 31))]).count == 1, "calendar: an event without a length still shows")
    // Apple ends an all-day event a second before midnight, others at midnight.
    let trip = event("Trip", at(12, 24), at(12, 26, 23, 59), allDay: true)
    check((23...27).map { DayEvent.on(at(12, $0), from: [trip]).count } == [0, 1, 1, 1, 0], "calendar: all-day events cover their own days")

    var nine = PlanTask(title: "Nine", emoji: "a", color: 0, minutes: 10, timeOfDay: .morning, startMinute: 540, startDate: "2026-12-22")
    nine.date = "2026-12-22"
    var free = PlanTask(title: "Free", emoji: "a", color: 0, minutes: 10, timeOfDay: .morning, startDate: "2026-12-22")
    free.date = "2026-12-22"
    let events = DayEvent.on(at(12, 22), from: [event("Eight", at(12, 22, 8), at(12, 22, 9)), event("Ten", at(12, 22, 10), at(12, 22, 11))])
    let mixed = PlanEntry.mix([nine, free], events).map { entry -> String in
        switch entry {
        case .task(let t): return t.title
        case .event(let e): return e.event.title
        }
    }
    check(mixed == ["Eight", "Nine", "Ten", "Free"], "calendar: events sit among the tasks by time")
    var lecture = event("Physics", at(12, 22, 9, 30), at(12, 22, 10, 45))
    lecture.place = "Hall B"
    lecture.color = 0x3366FF
    let task = DayEvent.on(at(12, 22), from: [lecture]).first?.task(on: at(12, 22))
    check(task?.startMinute == 570 && task?.minutes == 75 && task?.notes == "Hall B" && task?.color == TaskColor.custom + 0x3366FF && task?.date == "2026-12-22", "calendar: an event becomes a task")

    let today = at(12, 22, 15)
    let rent = PhoneReminder(id: "1", title: "Pay rent", notes: "IBAN in mail", list: "Home", due: DateComponents(year: 2026, month: 12, day: 24, hour: 18, minute: 30), priority: 1)
    let planned = rent.task(today: today)
    check(rent.isPlanned && planned?.date == "2026-12-24" && planned?.startMinute == 1110 && planned?.timeOfDay == .evening && planned?.notes == "IBAN in mail", "reminders: one with a day goes into the plan")
    var late = rent
    late.due = DateComponents(year: 2026, month: 12, day: 1)
    check(late.task(today: today)?.date == "2026-12-22" && late.task(today: today)?.startMinute == nil, "reminders: an overdue one lands on today")
    late.repeatDays = [2, 4]
    check(late.task(today: today)?.repeatDays == [2, 4] && late.task(today: today)?.date == nil && late.task(today: today)?.startDate == "2026-12-22", "reminders: a repeating one becomes a routine")
    late.due = nil
    check(!late.isPlanned && late.task(today: today) == nil && late.item.priority == .high && late.item.notes == "IBAN in mail", "reminders: one without a day goes onto a list")
}

// MARK: Widgets

do {
    typealias Item = PlanSnapshot.Item
    func item(_ id: String, _ start: Int?, _ minutes: Int = 30, status: String? = nil, event: Bool? = nil) -> Item {
        Item(id: id, title: id, emoji: "a", color: 0, start: start, minutes: minutes, status: status, isEvent: event)
    }
    let items = [item("birthday", nil, 0, event: true), item("dentist", nil, 10), item("wake", 420, status: "done"), item("shower", 460), item("lecture", 570, 75, event: true), item("lunch", 750), item("read", 1260)]
    let morning = PlanMoment(items: items, minute: 455)
    check(morning.next?.id == "shower" && morning.total == 5 && morning.finished == 1 && !morning.isWrapped, "widget: what's next is the task that comes up")
    check(morning.rows(10).map { $0.id } == ["birthday", "shower", "lecture", "lunch", "read", "dentist", "wake"], "widget: rows go from now on, with what's done last")
    let noon = PlanMoment(items: items, minute: 760)
    check(noon.next?.id == "lunch" && noon.rows(4).map { $0.id } == ["birthday", "lunch", "read", "dentist"], "widget: a task that's under way is still next")
    check(noon.rows(10).map { $0.id } == ["birthday", "lunch", "read", "dentist", "shower", "wake"], "widget: missed tasks sink, events that are over go")
    check(PlanMoment(items: items, minute: 1430).next?.id == "dentist", "widget: with no times left, the first open thing is next")
    check(PlanMoment.changes(in: items, after: 740) == [750, 781, 1260, 1291], "widget: it changes when something begins or is over")

    let snapshot = PlanSnapshot(days: [.init(key: "2026-12-22", items: items)], streak: 4, milestone: 3, theme: "dark")
    let tapped = snapshot.applying([WidgetTap(id: "shower", day: "2026-12-22", done: true), WidgetTap(id: "wake", day: "2026-12-22", done: false), WidgetTap(id: "gone", day: "2026-12-22", done: true)])
    check(tapped.items(on: "2026-12-22").filter { $0.status == "done" }.map { $0.id } == ["shower"], "widget: ticking off shows at once")
    check((try? JSONDecoder().decode(PlanSnapshot.self, from: JSONEncoder().encode(tapped))) == tapped, "widget: the copy of the plan survives saving")
    check(PlanMoment(items: [], minute: 0).next == nil && !PlanMoment(items: [], minute: 0).isWrapped, "widget: an empty day isn't all done")

    for link in [OrbitLink.today, .task(id: "A-1", day: "2026-12-22"), .focus, .add, .brainDump, .progress] {
        check(OrbitLink(link.url) == link, "links: \(link.url.absoluteString)")
    }
    check(OrbitLink(URL(string: "https://example.com/today")!) == nil && OrbitLink(URL(string: "orbitplanner://other")!) == nil, "links: anything else is ignored")
}

// MARK: Dragging, leftovers and tags (the same cases as tests/arrange.test.ts in the Windows app)

do {
    var n = 0
    func plan(_ title: String, at start: Int? = nil, _ minutes: Int = 30) -> PlanTask {
        n += 1
        var t = task(title, .morning)
        t.startMinute = start
        t.minutes = minutes
        t.createdAt = Date(timeIntervalSince1970: 1_796_083_200 + Double(n) * 60)
        return t
    }
    func order(_ tasks: PlanTask...) -> String { tasks.sorted(by: Arrange.ordering).map { $0.title }.joined(separator: " ") }
    typealias Spot = Arrange.Spot

    let (a, b, c, d) = (plan("a"), plan("b", at: 540), plan("c"), plan("d", at: 480))
    check(order(a, b, c, d) == "d b a c", "arrange: the old order until something is moved")

    let (nine, ten, free) = (plan("nine", at: 540), plan("ten", at: 600), plan("free"))
    let gap = Arrange.drop(free, into: .morning, before: [nine], after: [ten])
    check(gap == Spot(timeOfDay: .morning, order: 570), "arrange: a free task goes between two others")
    check(order(nine, ten, Arrange.placed(free, at: gap), plan("early", at: 480)) == "early nine free ten", "arrange: and stays there")
    check(order(a, c, Arrange.placed(free, at: Arrange.drop(free, into: .morning, before: [], after: [a, c]))) == "free a c", "arrange: goes first")
    check(order(c, free, Arrange.placed(a, at: Arrange.drop(a, into: .morning, before: [c, free], after: []))) == "c free a", "arrange: goes last")

    var list = [plan("p"), plan("q"), plan("r"), plan("s")]
    var held = true
    for _ in 0..<24 {
        let last = list[3]
        let moved = Arrange.placed(last, at: Arrange.drop(last, into: .morning, before: [list[0]], after: [list[1], list[2]]))
        list = (Array(list.prefix(3)) + [moved]).sorted(by: Arrange.ordering)
        held = held && list[1].title == last.title
    }
    check(held, "arrange: free tasks can be reordered again and again")

    let (eight, atTen, atNine, eleven) = (plan("8", at: 480), plan("10", at: 600), plan("9", at: 540), plan("11", at: 660))
    check(Arrange.drop(atNine, into: .morning, before: [eight], after: [atTen]) == Spot(timeOfDay: .morning, startMinute: 540), "arrange: a time that fits is kept")
    check(Arrange.drop(eleven, into: .morning, before: [eight], after: [atTen]) == Spot(timeOfDay: .morning, startMinute: 510), "arrange: or it's the time after the one above")
    check(Arrange.drop(plan("c", at: 700), into: .morning, before: [plan("a", at: 480, 90)], after: [plan("b", at: 500)]).startMinute == 490, "arrange: fits into a gap that's too small")
    check(Arrange.drop(plan("b", at: 600, 20), into: .morning, before: [], after: [eight]).startMinute == 460, "arrange: ends before the first one")
    check(Arrange.drop(atNine, into: .evening, before: [], after: []) == Spot(timeOfDay: .evening, startMinute: 1140), "arrange: another part of the day has its own time")
    check(Arrange.drop(atNine, into: .evening, before: [plan("dinner", at: 1140, 60)], after: []).startMinute == 1200, "arrange: after dinner")
    check(Arrange.drop(atNine, into: .morning, before: [], after: [plan("x", at: 10)]).startMinute == 0, "arrange: never before midnight")
    check(Arrange.drop(atNine, into: .afternoon, before: [plan("lunch", at: 1000, 60)], after: []).startMinute == 1019, "arrange: never past its part of the day")
    check(Arrange.drop(atNine, into: .anytime, before: [], after: []) == Spot(timeOfDay: .anytime), "arrange: no time in Anytime")

    var (r1, r2) = (plan("shower", at: 420), plan("breakfast", at: 450))
    r1.repeatDays = [2, 3]; r2.repeatDays = [2, 3]
    check(Arrange.spot(for: free, in: .morning, before: [r1, r2], after: [nine], grouping: true).order == 510, "arrange: the folded routine doesn't count")
    check(Arrange.spot(for: free, in: .morning, before: [r1, r2], after: [nine], grouping: false).order == 495, "arrange: unless routines aren't folded")
}

do {
    let now = Day.date(Day.date(fromKey: "2026-12-22")!, minute: 14 * 60)
    func on(_ title: String, _ date: String, start: Int? = nil) -> PlanTask {
        var t = task(title); t.date = date; t.startDate = date; t.startMinute = start; return t
    }
    var data = AppData()
    var routine = on("routine", "2026-12-10"); routine.repeatDays = [1, 2]; routine.date = nil
    let done = on("done", "2026-12-20")
    data.tasks = [on("two weeks", "2026-12-08"), on("yesterday", "2026-12-21"), done, on("old", "2026-12-01"), on("today", "2026-12-22"), routine]
    data.status["2026-12-20"] = [done.id.uuidString: .done]
    check(Leftovers.find(data, now: now).map { "\($0.task.title) \($0.key)" } == ["yesterday 2026-12-21", "two weeks 2026-12-08"], "leftovers: what never got done, newest first, for two weeks")
    var late = on("t", "2026-12-21", start: 600); late.order = 5
    let today = Leftovers.carried(late, to: "2026-12-22", now: now)
    check(today.date == "2026-12-22" && today.startMinute == nil && today.timeOfDay == .anytime && today.order == nil, "leftovers: a time that's gone by is dropped")
    check(Leftovers.carried(late, to: "2026-12-23", now: now).startMinute == 600, "leftovers: tomorrow it's kept")
    let bank = on("call the bank", "2026-12-21")
    data.tasks.append(bank)
    data.game["moved/\(bank.id.uuidString)"] = .int(2)
    check(Leftovers.askWhy(Leftovers.find(data, now: now), game: data.game)?.task.id == bank.id, "leftovers: it asks about what was put off most")
    data.game["block/2026-12-21|\(bank.id.uuidString)"] = .string("no energy")
    check(Leftovers.askWhy(Leftovers.find(data, now: now), game: data.game) == nil, "leftovers: and only once a day")
}

do {
    check(Tags.clean([" #Work ", "work", "", "deep  focus", "##home"]) == ["Work", "deep focus", "home"], "tags: tidied")
    var plain = task("plain")
    guard case .object(let old) = SyncCoding.json(plain) else { fatalError() }
    check(old["tags"] == nil && old["order"] == nil && old["autoStart"] == nil, "tasks: new details aren't written until they're used")
    plain.tags = ["work"]; plain.order = 570.25; plain.autoStart = true; plain.subtasks = [Subtask(title: "s", minutes: 5)]
    check(SyncCoding.value(PlanTask.self, from: SyncCoding.json(plain)).map { SyncCoding.json($0) } == SyncCoding.json(plain), "tasks: new details come back the same")
    let lists = [TodoItem(title: "i", emoji: "📝", tags: ["Work", "home"])]
    var data = AppData(); data.tasks = [plain]; data.lists[0].items = lists
    check(Tags.all(in: data) == ["work", "home"], "tags: the most used first, whatever their capitals")
}

// MARK: The game (docs/game.md). The rules have their own tests in the Windows app; here it's whether this app speaks with them.

/// Someone playing: does things and keeps the records, like the store does.
final class Player {
    var data = AppData()
    var generation = 0
    let rules = GameRules(source: { try? String(contentsOfFile: "Orbit/Resources/Game/game.js", encoding: .utf8) })
    var view: GameView?

    @discardableResult
    func run(_ actions: GameAction..., on date: Date = Date(), ticked: Bool = false) -> GameView? {
        generation += 1
        guard let answer = rules.runAndWait(GameInput(data, date: date, ticked: ticked), records: data.game, generation: generation, actions: actions) else { return nil }
        for (key, value) in answer.changes { data.game[key] = value == .null ? nil : value }
        view = answer.view
        return answer.view
    }

    func add(_ title: String, _ minutes: Int, on date: Date, done: Bool = false) -> PlanTask {
        let key = Day.key(date)
        let task = PlanTask(title: title, emoji: "✨", color: 0, minutes: minutes, timeOfDay: .anytime, date: key, startDate: key)
        data.tasks.append(task)
        if done { data.status[key, default: [:]][task.id.uuidString] = .done }
        return task
    }
}

do {
    let noon = Day.date(Date(), minute: 12 * 60), today = Day.key(noon)
    let me = Player()
    me.data.onboarded = true
    let run = me.add("Exercise", 30, on: noon), odd = me.add("Recalibrate the telescope", 40, on: noon), court = me.add("Moot court", 480, on: Day.add(2, to: noon))
    let start = me.run(on: noon)
    check(start != nil, "game: the rules load and answer (\(me.rules.problem ?? "no problem"))")
    check(start?.price(of: run.id).map { $0.p == 5 && $0.by == "list" && !$0.rough && !$0.why.isEmpty } ?? false, "game: exercise has its price from the list")
    check(start?.price(of: odd.id).map { $0.rough && $0.by == "guess" } ?? false && start?.unpriced == [odd.id.uuidString], "game: something nobody knows gets a rough price, and waits for Claude")
    check(start?.price(of: court.id)?.big == true, "game: moot court fills its day")
    check(start?.today.score.day == today && start?.today.score.points == 0 && (start?.today.score.bar ?? 0) > 0, "game: today starts at nothing, with a bar")

    me.data.status[today] = [run.id.uuidString: .done]
    let first = me.run(on: noon, ticked: true)
    check(first?.today.score.points == 7 && first?.paid(for: run.id, on: today)?.p == 5, "game: exercise pays 5, and the first thing of the day 2 more")
    check(me.data.game["earn/\(today)|\(run.id.uuidString)"] != nil, "game: what was earned is a record of its own")
    let harder = me.run(.felt(day: today, id: run.id, harder: true), on: noon)
    check(harder?.paid(for: run.id, on: today).map { $0.p == 6 && $0.felt == 1 } ?? false, "game: harder than that pays a point more")
    let mine = me.run(.price(id: odd.id, points: 6, why: "Fiddly", big: false, by: "you"), on: noon)
    check(mine?.price(of: odd.id).map { $0.p == 6 && $0.by == "you" && $0.why == "Fiddly" } ?? false && mine?.unpriced.isEmpty == true, "game: your own price counts")
    let part = me.run(.part(day: today, id: odd.id, share: 0.5, said: "Found the manual"), on: noon)
    check(part?.paid(for: odd.id, on: today).map { $0.part == 0.5 && $0.p == 3 } ?? false, "game: half of it pays half")
    check(me.run(.unpart(day: today, id: odd.id), on: noon)?.paid(for: odd.id, on: today) == nil, "game: and it can be taken back")
    let before = me.view?.today.score.bar ?? 0
    let less = me.run(.cut(day: today), on: noon)
    check(less?.today.cut == true && (less?.today.score.bar ?? 99) < before, "game: too much today makes the bar smaller")
    let more = me.run(.more(day: today), on: noon)
    check(more?.today.more == true, "game: give me more is remembered")

    // A goal with a step, a count and something for this week.
    let word = me.rules.word(for: "Finish my degree")
    check(word.hasPrefix("Finish my degree#") && word.count > 18, "game: a new planet gets a word of its own")
    me.data.game["goal/D"] = .object(["title": .string("Finish my degree"), "emoji": .string("🎓"), "kind": .string("planet"), "measure": .string("finish"), "made": .string(today), "word": .string(word)])
    me.data.game["goal/M"] = .object(["title": .string("Pass physics"), "emoji": .string("⚛️"), "kind": .string("moon"), "measure": .string("finish"), "made": .string(today), "of": .string("D"), "share": .int(40)])
    me.data.game["goal/B"] = .object(["title": .string("Read 12 books"), "emoji": .string("📖"), "kind": .string("moon"), "measure": .string("count"), "target": .int(12), "unit": .string("books"), "made": .string(today)])
    let study = me.add("Study physics", 45, on: noon)
    let dust = me.run(.link(task: study.id, goal: "M"), .tally(goal: "B", day: today), on: noon)?.planets.first
    check(dust?.goal.title == "Finish my degree" && dust?.stage == 1 && dust?.stages.count == 8 && dust?.secret == true && dust?.moons == ["M"], "game: a long goal is a planet, and starts as dust")
    let linked = me.run(.far(goal: "M", done: 50, day: today), on: noon)
    let planet = linked?.planets.first
    check(planet?.stage == 4 && planet?.secret == false && planet?.kind.hasSuffix(" world") == true, "game: past ten percent it shows what it is")
    check(linked?.goal("M").map { $0.progress == 50 && $0.of == "D" && $0.share == 40 && $0.tasks == [study.id.uuidString] && $0.judged?.by == "you" } ?? false, "game: its big step knows its task and how far it is")
    check(planet?.goal.progress == 20, "game: half of 40 percent is 20 percent of the planet")
    check(linked?.goal("B").map { $0.count == 1 && $0.target == 12 && $0.unit == "books" } ?? false, "game: books are counted")
    check(linked?.openGoals.map { $0.id } == ["D", "M", "B"], "game: the goals a task can be for")

    // A probe, once a good day has earned one.
    me.data.status[today]?[study.id.uuidString] = .done
    let level = me.run(on: noon, ticked: true)
    check((level?.level.n ?? 0) >= 1 && level?.probes.isEmpty == false && level?.news.contains { $0.type == "level" } == true, "game: a good first day sends a probe, and that's news")
    if let probe = level?.probes.first {
        let find: JSONValue = .object(["k": .string("tree"), "d": .array([.double(0.1), .double(0.2), .double(0.97)]), "s": .int(3735928559), "a": .int(0), "p": .string("flat"), "z": .int(2)])
        let sent = me.run(.send(probe: probe, goal: "D", find: find, day: today, at: 1), .seen(level?.news.map { $0.key } ?? []), on: noon)
        let found = sent?.planets.first?.finds.first
        check(found?.k == "tree" && found?.n == 1 && found?.s == 3735928559 && found?.d == [0.1, 0.2, 0.97] && sent?.probes.contains(probe) == false && sent?.news.isEmpty == true, "game: what a probe finds is on the planet")
    }
    check(me.rules.finds.count > 60 && me.rules.finds["tree"]?.sizes.count == 3 && me.rules.finds["aurora"]?.isSky == true && me.rules.finds["tree"]?.isSky == false, "game: everything that can be found has its names")

    // A break, and a day without anything.
    let rest = me.run(.rest(from: Day.key(Day.add(1, to: noon)), to: Day.key(Day.add(3, to: noon))), on: noon)
    let away = GameRecords.breaks(me.data.game)
    check(rest?.rest == nil && away(Day.key(Day.add(2, to: noon))) && !away(Day.key(Day.add(4, to: noon))) && !away(today), "game: a break has its days")
    let active: Set<String> = [Day.key(Day.add(0, to: noon)), Day.key(Day.add(-3, to: noon)), Day.key(Day.add(-4, to: noon))]
    let quiet: Set<String> = [Day.key(Day.add(-1, to: noon)), Day.key(Day.add(-2, to: noon))]
    check(Streaks.current(active: active, today: noon, gentle: false) == 1 && Streaks.current(active: active, today: noon, gentle: false, resting: { quiet.contains($0) }) == 3, "streaks: days on a break neither count nor break one")

    // What it all looks like when it travels.
    let flat = SyncV2.flatten(me.data)
    check(me.data.game.allSatisfy { flat[$0.key] == $0.value }, "game: its records travel by themselves")
    check(GameRecords.isKey("earn/x") && GameRecords.isKey("time/x") && !GameRecords.isKey("task/x") && !GameRecords.isKey("earn"), "game: it knows its own records")
    var base = AppData(); base.game = ["earn/a": .int(1), "goal/x": .string("old")]
    var here = base; here.game["earn/b"] = .int(2); here.game["earn/a"] = nil
    var there = base; there.game["earn/c"] = .int(3); there.game["goal/x"] = .string("new")
    check(SyncMerge.merge(base: base, local: here, remote: there).game == ["earn/b": .int(2), "earn/c": .int(3), "goal/x": .string("new")], "game: both devices' records are kept")

    let clock = Date()
    for i in 0..<20 { _ = me.rules.runAndWait(GameInput(me.data, date: noon), records: me.data.game, generation: 5000, actions: i == 0 ? [] : [.cut(day: today)]) }
    print("     (the rules take \(Int(Date().timeIntervalSince(clock) * 50)) ms a time here)")
}

do {
    var start = AppData()
    start.tasks = [task("Shared")]
    var (a, b) = pair(start)
    a.data.game["earn/2026-12-14|x"] = .object(["p": .int(5), "n": .int(1)])
    a.data.game["goal/g"] = .object(["title": .string("Learn the piano"), "kind": .string("planet")])
    a.sync(seeing: [b.file], at: second(10))
    b.sync(seeing: [a.file], at: second(11))
    check(b.data.game == a.data.game && b.data.game.count == 2, "sync v2: the game reaches the other device")
    b.data.game["earn/2026-12-14|x"] = nil
    b.sync(seeing: [a.file], at: second(20))
    a.sync(seeing: [b.file], at: second(21))
    check(a.data.game["earn/2026-12-14|x"] == nil && a.data.game["goal/g"] != nil, "sync v2: and so does taking something back")
}

do {
    let gemini = GeminiClient(key: FakeGemini.key, session: FakeGemini.session())
    FakeGemini.reset()
    FakeGemini.says = #"{"prices":[{"i":1,"points":4.4,"why":" Takes   patience ","whole":false},{"i":2,"points":12,"why":"x","whole":false},{"i":1,"points":9,"why":"again","whole":false},{"i":3,"points":6,"why":"All day","whole":true},{"i":7,"points":3,"why":"","whole":false}]}"#
    let prices = (try? settle { try await gemini.prices(for: [(title: "Fix the bike", minutes: 40), (title: "B", minutes: 5), (title: "Tournament", minutes: 480)], guide: "Stillness is hard for him: 5") }.get()) ?? []
    check(prices == [GeminiClient.RoughPrice(index: 0, points: 4, why: "Takes patience", whole: false), GeminiClient.RoughPrice(index: 2, points: 6, why: "All day", whole: true)], "Gemini: rough prices, one for each task it was asked about")
    let asked = String(data: (try? JSONSerialization.data(withJSONObject: FakeGemini.asked.last?.body ?? [:])) ?? Data(), encoding: .utf8) ?? ""
    check(asked.contains("1. Fix the bike (40 minutes)") && asked.contains("Stillness is hard for him: 5"), "Gemini: it gets the names, the lengths and Claude's guide")
    FakeGemini.says = #"{"steps":[{"title":"Pick a topic","share":10},{"title":"Read ten papers","share":30},{"title":"","share":5},{"title":"Write it","share":80}],"first":"Open the list of topics","emoji":"🎓"}"#
    let map = try? settle { try await gemini.goalSteps(for: "Write my thesis", due: "2027-06-01") }.get()
    check(map?.steps.map { $0.title } == ["Pick a topic", "Read ten papers", "Write it"] && map?.steps.reduce(0) { $0 + $1.share } == 100 && map?.emoji == "🎓" && map?.first == "Open the list of topics", "Gemini: a goal's big steps add up to all of it")
    FakeGemini.says = #"{"share":140}"#
    check((try? settle { try await gemini.share(of: "Report", minutes: 60, said: "all of it") }.get()) == 0.95, "Gemini: part of something is never all of it")
    FakeGemini.says = #"{"nothing":1}"#
    check(trouble(settle { try await gemini.share(of: "Report", minutes: 60, said: "hm") }) == .badReply, "Gemini: no share is no answer")
    FakeGemini.reset()
}

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
