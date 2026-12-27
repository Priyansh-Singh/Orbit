import Foundation

/// Runs only when launched with `-demoScreen sync-selftest` (CI does this in the simulator).
/// Two simulated devices sync through a folder, then through a fake GitHub, edit while apart; both must agree.
enum SyncSelfTest {
    final class Tally {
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
    }

    @MainActor
    static func run() async {
        let tally = Tally()

        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("orbit-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        await scenario("folder", location: .folder(folder), session: nil, tally: tally) {
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        }
        try? FileManager.default.removeItem(at: folder)

        let server = FakeGitHub.start()
        server.put("README.md", "# orbit-data")
        await scenario("github", location: .gitHub(FakeGitHub.target(), token: FakeGitHub.token), session: FakeGitHub.session(), tally: tally) {
            server.names()
        }
        tally.check(server.names().contains("README.md"), "[github] other files in the repository are left alone")
        tally.check(server.notModified > 0, "[github] checking an unchanged repository costs nothing")

        print("SYNCTEST DONE fail=\(tally.failed) pass=\(tally.passed)")
        fflush(stdout)
        exit(tally.failed == 0 ? 0 : 1)
    }

    @MainActor
    private static func scenario(_ label: String, location: SyncEngine.Location, session: URLSession?, tally: Tally, files: () -> [String]) async {
        func check(_ ok: Bool, _ name: String) { tally.check(ok, "[\(label)] \(name)") }
        let today = Date()

        // Device A has been in use; device B is a fresh install.
        let storeA = AppStore(testData: Demo.sampleData())
        let storeB = AppStore(testData: AppData())
        let a = SyncEngine(namespace: "selftest-a-\(label)")
        let b = SyncEngine(namespace: "selftest-b-\(label)")
        if let session = session {
            a.gitHubSession = session
            b.gitHubSession = session
        }
        a.attach(storeA, restore: false)
        b.attach(storeB, restore: false)

        // A turns sync on and uploads its data.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            a.connect(location, choice: .keepThisDevice, remote: nil) { done.resume() }
        }
        let written = files()
        check(written.contains { $0.hasPrefix(SyncEngine.devicePrefix) && $0.hasSuffix(".json") }, "first device writes its own sync file")
        check(!written.contains(SyncEngine.fileName), "Orbit.json is no longer written")
        check(a.state == .idle, "first device reports synced")
        if case .gitHub = location {
            check(a.kind == .gitHub && a.folderName == FakeGitHub.target().fullName, "Settings shows the repository")
            check(TokenVault.load(account: "selftest-a-\(label)") == FakeGitHub.token, "the token is kept on the device")
        }

        // B finds A's data and restores from it.
        let found: FolderSnapshot? = await withCheckedContinuation { (done: CheckedContinuation<FolderSnapshot?, Never>) in
            b.inspect(location) { result in done.resume(returning: (try? result.get()) ?? nil) }
        }
        check(found != nil, "second device finds the first device's data")
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            b.connect(location, choice: .useFolderCopy, remote: found) { done.resume() }
        }
        check(storeB.data.tasks.count == storeA.data.tasks.count, "second device gets every task")
        check(storeB.data.onboarded, "restoring skips onboarding")
        check(storeB.data.userName == storeA.data.userName, "second device gets the name")

        // Both devices make changes before syncing again.
        guard let breakfast = storeA.data.tasks.first(where: { $0.title == "Breakfast" }),
              let rent = storeB.data.tasks.first(where: { $0.title == "Pay rent" }),
              let groceries = storeB.data.lists.first(where: { $0.name == "Groceries" }) else {
            check(false, "sample data present")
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
        // Points are worked out a moment after the data changes, so both get a few rounds to agree on them.
        for _ in 0..<8 {
            try? await Task.sleep(nanoseconds: 400_000_000)
            await syncAndWait(a)
            await syncAndWait(b)
            if SyncMerge.shared(storeA.data) == SyncMerge.shared(storeB.data) { break }
        }
        let paid = "earn/\(Day.key(today))|\(breakfast.id.uuidString)"
        check(storeA.data.game[paid] != nil && storeB.data.game[paid] == storeA.data.game[paid], "points for Breakfast reach both devices")
        check(storeB.game?.today.score.points ?? 0 > 0 && storeB.game?.today.score == storeA.game?.today.score, "both count the same points today")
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

        if case .gitHub = location {
            // Nothing new anywhere: these rounds should only ask GitHub "has anything changed?".
            await syncAndWait(a)
            await syncAndWait(a)
            check(a.state == .idle, "quiet rounds sync cleanly")
        }

        // Turning sync off keeps this device's data.
        let before = storeB.data.tasks.count
        b.disconnect()
        check(b.state == .off && storeB.data.tasks.count == before, "turning sync off keeps data")
        a.disconnect()
        if case .gitHub = location {
            check(TokenVault.load(account: "selftest-a-\(label)") == nil, "turning sync off forgets the token")
        }
    }

    @MainActor
    private static func syncAndWait(_ engine: SyncEngine) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            engine.sync { done.resume() }
        }
    }
}
