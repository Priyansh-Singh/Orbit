import Foundation

/// Runs only when launched with `-demoScreen sync-selftest` (CI does this in the simulator).
/// Two simulated devices share a temporary folder and edit while apart; then both must agree.
enum SyncSelfTest {
    @MainActor
    static func run() async {
        var passed = 0
        var failed = 0
        func check(_ ok: Bool, _ name: String) {
            if ok {
                passed += 1
                print("SYNCTEST ok   \(name)")
            } else {
                failed += 1
                print("SYNCTEST FAIL \(name)")
            }
        }

        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("orbit-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let today = Date()

        // Device A has been in use; device B is a fresh install.
        let storeA = AppStore(testData: Demo.sampleData())
        let storeB = AppStore(testData: AppData())
        let a = SyncEngine(namespace: "selftest-a")
        let b = SyncEngine(namespace: "selftest-b")
        a.attach(storeA, restore: false)
        b.attach(storeB, restore: false)

        // A turns sync on and uploads its data.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            a.connect(folder, choice: .keepThisDevice, remote: nil) { done.resume() }
        }
        let written = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        check(written.contains { $0.hasPrefix(SyncEngine.devicePrefix) && $0.hasSuffix(".json") }, "first device writes its own sync file")
        check(!written.contains(SyncEngine.fileName), "Orbit.json is no longer written")
        check(a.state == .idle, "first device reports synced")

        // B finds A's data and restores from it.
        let found: FolderSnapshot? = await withCheckedContinuation { (done: CheckedContinuation<FolderSnapshot?, Never>) in
            b.inspect(folder) { result in done.resume(returning: (try? result.get()) ?? nil) }
        }
        check(found != nil, "second device finds the folder's data")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            b.connect(folder, choice: .useFolderCopy, remote: found) { done.resume() }
        }
        check(storeB.data.tasks.count == storeA.data.tasks.count, "second device gets every task")
        check(storeB.data.onboarded, "restoring skips onboarding")
        check(storeB.data.userName == storeA.data.userName, "second device gets the name")

        // Both devices make changes before syncing again.
        guard let breakfast = storeA.data.tasks.first(where: { $0.title == "Breakfast" }),
              let rent = storeB.data.tasks.first(where: { $0.title == "Pay rent" }),
              let groceries = storeB.data.lists.first(where: { $0.name == "Groceries" }) else {
            check(false, "sample data present")
            finish(passed: passed, failed: failed, folder: folder)
            return
        }
        storeA.toggleDone(breakfast, on: today)
        let expectedCompleted = storeA.data.totalCompleted
        storeA.add(PlanTask(title: "From A", emoji: "🅰️", color: 0, minutes: 10, timeOfDay: .anytime,
                            date: Day.key(today), startDate: Day.key(today)))
        storeA.addFocus(minutes: 20, on: today)
        let expectedFocus = storeA.focusMinutes(on: today)
        storeB.delete(rent, onlyOn: nil)
        storeB.add(PlanTask(title: "From B", emoji: "🅱️", color: 1, minutes: 10, timeOfDay: .evening,
                            date: Day.key(today), startDate: Day.key(today)))
        storeB.addItem("Milk", priority: .none, to: groceries.id)
        storeB.updateSettings { $0.haptics = false }

        await syncAndWait(a)
        await syncAndWait(b)
        await syncAndWait(a)

        for (name, store) in [("A", storeA), ("B", storeB)] {
            let titles = Set(store.data.tasks.map { $0.title })
            check(titles.contains("From A") && titles.contains("From B"), "\(name) has both new tasks")
            check(!titles.contains("Pay rent"), "\(name) sees the deleted task gone")
            check(store.status(of: breakfast, on: today) == .done, "\(name) sees Breakfast done")
            let milk = store.data.lists.first(where: { $0.name == "Groceries" })?.items.contains(where: { $0.title == "Milk" }) ?? false
            check(milk, "\(name) has the new grocery item")
            check(store.data.lists.filter({ $0.isDefault }).count == 1, "\(name) has one To-do list")
            check(store.data.totalCompleted == expectedCompleted, "\(name) completed count isn't doubled")
            check(store.focusMinutes(on: today) == expectedFocus, "\(name) focus minutes add up once")
        }
        check(storeA.data.settings.haptics && !storeB.data.settings.haptics, "settings stay per device")
        check(SyncMerge.shared(storeA.data) == SyncMerge.shared(storeB.data), "both devices end up identical")
        check(a.state == .idle && b.state == .idle, "no sync errors")

        // An edit made while a sync is running is kept and sent on the next round.
        storeB.add(PlanTask(title: "Late edit", emoji: "⏰", color: 2, minutes: 5, timeOfDay: .anytime,
                            date: Day.key(today), startDate: Day.key(today)))
        b.sync()
        storeB.add(PlanTask(title: "During sync", emoji: "🌀", color: 3, minutes: 5, timeOfDay: .anytime,
                            date: Day.key(today), startDate: Day.key(today)))
        await syncAndWait(b)
        await syncAndWait(a)
        let lateTitles = Set(storeA.data.tasks.map { $0.title })
        check(lateTitles.contains("Late edit") && lateTitles.contains("During sync"), "edits made during a sync reach the other device")

        // Turning sync off keeps this device's data.
        let before = storeB.data.tasks.count
        b.disconnect()
        check(b.state == .off && storeB.data.tasks.count == before, "turning sync off keeps data")

        finish(passed: passed, failed: failed, folder: folder)
    }

    @MainActor
    private static func syncAndWait(_ engine: SyncEngine) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            engine.sync { done.resume() }
        }
    }

    private static func finish(passed: Int, failed: Int, folder: URL) {
        try? FileManager.default.removeItem(at: folder)
        print("SYNCTEST DONE fail=\(failed) pass=\(passed)")
        fflush(stdout)
        exit(failed == 0 ? 0 : 1)
    }
}
