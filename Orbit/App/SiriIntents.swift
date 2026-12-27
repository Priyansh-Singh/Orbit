import AppIntents
import Foundation

// What Siri, Shortcuts, Spotlight and the Action button can do with Orbit. None of it needs setting up.

/// "Hey Siri, add a task in Orbit." It understands days, times and lengths, as the brain dump does.
struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a task"
    static let description = IntentDescription("Say it any way you like, such as \"call mom tomorrow at 5\". Orbit works out the day, the time and the length.")

    @Parameter(title: "Task", requestValueDialog: IntentDialog("What do you need to do?"))
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$text) to Orbit") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.live
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { throw $text.needsValueError("What do you need to do?") }
        var found = BrainDumpParser.parse(words)
        if found.isEmpty {
            found = [ParsedTask(title: words, emoji: EmojiGuesser.emoji(for: words), timeOfDay: .anytime, startMinute: nil, minutes: EmojiGuesser.minutes(for: words), priority: Priority.none, dayOffset: 0)]
        }
        let tasks = found.map { p -> PlanTask in
            let day = Day.key(Day.add(p.dayOffset, to: Date()))
            return PlanTask(title: p.title, emoji: p.emoji, color: p.title.count % Pastel.allCases.count, minutes: p.minutes,
                            timeOfDay: p.timeOfDay, startMinute: p.startMinute, date: day, startDate: day)
        }
        tasks.forEach { store.add($0) }
        await Siri.finish()
        guard tasks.count == 1, let task = tasks.first, let first = found.first else {
            return .result(dialog: Siri.say("Added \(tasks.count) tasks to Orbit."))
        }
        let day = Day.shortTitle(Day.add(first.dayOffset, to: Date()))
        let when = task.startMinute.map { "\(day) at \(Day.timeString($0))" } ?? (task.timeOfDay == .anytime ? day : "\(day), \(task.timeOfDay.label.lowercased())")
        return .result(dialog: Siri.say("Added \(task.title), \(when)."))
    }
}

/// "What's next in Orbit?"
struct NextTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "What's next"
    static let description = IntentDescription("Says the next thing in today's plan.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        WidgetBridge.collect(into: .live)
        let moment = Siri.today()
        guard let next = moment.next else {
            return .result(dialog: Siri.say(moment.isWrapped ? "Everything's done for today. Enjoy the rest of it." : "Nothing's planned for today."))
        }
        let left = moment.tasks.filter { $0.isOpen }.count - 1
        let more = left > 0 ? " Then \(left) more." : ""
        guard let start = next.start else { return .result(dialog: Siri.say("\(next.title), whenever it suits you.\(more)")) }
        return .result(dialog: Siri.say(start > moment.minute ? "\(next.title), at \(Day.timeString(start)).\(more)" : "\(next.title), now.\(more)"))
    }
}

/// "I'm done in Orbit."
struct FinishNextIntent: AppIntent {
    static let title: LocalizedStringResource = "Finish what I'm doing"
    static let description = IntentDescription("Ticks off the next task in today's plan.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.live
        WidgetBridge.collect(into: store)
        guard let next = Siri.today().next, let task = UUID(uuidString: next.id).flatMap({ store.task(withId: $0) }) else {
            return .result(dialog: Siri.say("There's nothing left to finish today."))
        }
        store.toggleDone(task, on: Date())
        await Siri.finish()
        let after = Siri.today().next.map { " Next up: \($0.title)." } ?? " That was the last one."
        return .result(dialog: Siri.say("Nice, \(task.title) is done.\(after)"))
    }
}

/// "Start a focus timer in Orbit."
struct StartFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a focus timer"
    static let description = IntentDescription("Starts Orbit's focus timer.")
    static let openAppWhenRun = true

    @Parameter(title: "Minutes", default: 25, inclusiveRange: (1, 60))
    var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Focus for \(\.$minutes) minutes") }

    @MainActor
    func perform() async throws -> some IntentResult {
        let focus = FocusTimer.live
        // Whatever was running ends here, and its minutes count.
        if focus.phase == .running || focus.phase == .paused {
            let before = focus.taskId
            AppStore.live.addFocus(minutes: focus.stop(), task: before)
        }
        focus.detach()
        focus.reset()
        focus.minutes = min(60, max(1, minutes))
        focus.start()
        Router.shared.link = .focus
        return .result()
    }
}

/// "Brain dump in Orbit."
struct BrainDumpIntent: AppIntent {
    static let title: LocalizedStringResource = "Brain dump"
    static let description = IntentDescription("Opens the brain dump, where a jumble of thoughts becomes a plan.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.link = .brainDump
        return .result()
    }
}

@MainActor
private enum Siri {
    static func say(_ words: String) -> IntentDialog { IntentDialog(stringLiteral: words) }

    static func today() -> PlanMoment {
        let now = Date()
        return PlanMoment(items: WidgetBridge.snapshot(of: .live, days: 1, now: now).days.first?.items ?? [], minute: Day.minuteOfDay(now))
    }

    /// iOS may put the app to sleep as soon as Siri has answered, so everything is saved first.
    static func finish() async {
        AppStore.live.saveNow(wait: true)
        WidgetBridge.publish(.live)
        AppStore.live.rescheduleNotifications()
        SyncEngine.live.attach(.live, restore: true)
        SyncEngine.live.flush()
        if SyncEngine.live.isOn { SyncEngine.scheduleBackgroundRefresh() }
        await AppStore.live.rescheduleNotificationsNow()
    }
}

struct OrbitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(),
                    phrases: ["Add a task in \(.applicationName)", "Add a task to \(.applicationName)", "Add something to \(.applicationName)", "New task in \(.applicationName)"],
                    shortTitle: "Add a task", systemImageName: "plus.circle")
        AppShortcut(intent: NextTaskIntent(),
                    phrases: ["What's next in \(.applicationName)", "What's next on \(.applicationName)", "What should I do in \(.applicationName)"],
                    shortTitle: "What's next", systemImageName: "sparkles")
        AppShortcut(intent: FinishNextIntent(),
                    phrases: ["I'm done in \(.applicationName)", "Finish my task in \(.applicationName)", "Mark it done in \(.applicationName)"],
                    shortTitle: "I'm done", systemImageName: "checkmark.circle")
        AppShortcut(intent: StartFocusIntent(),
                    phrases: ["Start a focus timer in \(.applicationName)", "Focus with \(.applicationName)", "Start focusing in \(.applicationName)"],
                    shortTitle: "Focus", systemImageName: "timer")
        AppShortcut(intent: BrainDumpIntent(),
                    phrases: ["Brain dump in \(.applicationName)", "Plan my day in \(.applicationName)"],
                    shortTitle: "Brain dump", systemImageName: "brain")
    }
}
