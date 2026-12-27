import Foundation
import JavaScriptCore

/// Runs the rules of the game: game.js, made from src/game in the Windows app's repository (node planet/build.mjs), so both
/// apps and Claude always agree. It works away from the main thread, one call at a time.
final class GameRules {
    static let shared = GameRules()

    struct Answer {
        /// Records to write. `.null` takes one away.
        let changes: [String: JSONValue]
        let view: GameView
    }

    private struct Reply: Decodable {
        let changes: [String: JSONValue]
        let view: GameView
    }

    private let queue = DispatchQueue(label: "app.orbit.game", qos: .userInitiated)
    private let source: () -> String?
    private var context: JSContext?
    private var game: JSValue?
    /// Which copy of the records game.js has.
    private var loaded = -1
    /// What went wrong last, for the tests.
    private(set) var problem: String?

    init(source: @escaping () -> String? = { Bundle.main.url(forResource: "game", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }) {
        self.source = source
    }

    private func start() -> JSValue? {
        if let game = game { return game }
        guard let code = source(), let context = JSContext() else { return nil }
        context.exceptionHandler = { [weak self] _, error in self?.problem = error?.toString() }
        context.evaluateScript(code)
        self.context = context
        game = context.objectForKeyedSubscript("OrbitGame")
        return game
    }

    private func call(_ name: String, _ arguments: [Any]) -> String? {
        guard let value = start()?.invokeMethod(name, withArguments: arguments), value.isString else { return nil }
        return value.toString()
    }

    /// Does what's asked, settles the records and says how everything looks. `records` are handed over when `generation` is new.
    func run(_ input: GameInput, records: [String: JSONValue], generation: Int, actions: [GameAction], done: @escaping (Answer?) -> Void) {
        queue.async {
            let answer = self.runNow(input, records: records, generation: generation, actions: actions)
            DispatchQueue.main.async { done(answer) }
        }
    }

    /// The same, for the tests.
    func runAndWait(_ input: GameInput, records: [String: JSONValue], generation: Int, actions: [GameAction] = []) -> Answer? {
        queue.sync { runNow(input, records: records, generation: generation, actions: actions) }
    }

    private func runNow(_ input: GameInput, records: [String: JSONValue], generation: Int, actions: [GameAction]) -> Answer? {
        let encoder = JSONEncoder()
        func json<T: Encodable>(_ value: T) -> String { (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
        if generation != loaded {
            _ = start()?.invokeMethod("load", withArguments: [json(records)])
            loaded = generation
        }
        guard let text = call("run", [json(input), actions.isEmpty ? "" : json(actions.map { $0.json })]),
              let reply = try? JSONDecoder().decode(Reply.self, from: Data(text.utf8)) else {
            loaded = -1
            return nil
        }
        return Answer(changes: reply.changes, view: reply.view)
    }

    /// What something would be worth, before it's a task, and which goal it's probably for.
    func look(at title: String, minutes: Int, input: GameInput, done: @escaping (GameView.Price?, String?) -> Void) {
        queue.async {
            let price = self.call("price", [title, minutes]).flatMap { try? JSONDecoder().decode(GameView.Price.self, from: Data($0.utf8)) }
            let text = (try? JSONEncoder().encode(input)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            let goal = self.call("suggest", [text, title])
            DispatchQueue.main.async { done(price, goal.flatMap { $0.isEmpty ? nil : $0 }) }
        }
    }

    /// A word for a new planet, unlike any other.
    func word(for title: String) -> String {
        queue.sync { call("word", [title]) } ?? title
    }

    /// What finds are called.
    lazy var finds: [String: FindName] = {
        let text = self.queue.sync { self.start()?.objectForKeyedSubscript("finds")?.toString() } ?? "{}"
        return (try? JSONDecoder().decode([String: FindName].self, from: Data(text.utf8))) ?? [:]
    }()
}

/// The parts of the app's data that the rules look at. Only recent days travel: the older ones are settled already.
struct GameInput: Encodable {
    struct Task: Encodable {
        let id: String, title: String, minutes: Int, repeatDays: [Int], date: String?, startDate: String, endDate: String?, excludedDates: [String]
    }
    struct Item: Encodable { let id: String, title: String, minutes: Int?, done: Bool, doneAt: String? }
    struct List: Encodable { let items: [Item] }
    struct Mood: Encodable { let mood: Int }

    let today: String
    let tasks: [Task]
    let status: [String: [String: String]]
    let lists: [List]
    let moods: [String: Mood]
    let from: String
    /// Something was ticked off just now, at this many minutes after midnight.
    let now: Int?

    static let days = 35

    init(_ data: AppData, date: Date = Date(), ticked: Bool = false) {
        let first = Day.key(Day.add(-GameInput.days, to: date))
        today = Day.key(date)
        from = first
        now = ticked ? Day.minuteOfDay(date) : nil
        tasks = data.tasks.filter { $0.isRepeating || ($0.date ?? "") >= first || data.game["link/\($0.id.uuidString)"] != nil }.map {
            Task(id: $0.id.uuidString, title: $0.title, minutes: $0.minutes, repeatDays: $0.repeatDays, date: $0.date, startDate: $0.startDate, endDate: $0.endDate, excludedDates: $0.excludedDates)
        }
        status = data.status.filter { $0.key >= first }.mapValues { day in day.mapValues { $0.rawValue } }
        lists = data.lists.map { list in
            List(items: list.items.filter { !$0.done || ($0.doneAt.map { Day.key($0) } ?? "") >= first }.map {
                Item(id: $0.id.uuidString, title: $0.title, minutes: $0.minutes, done: $0.done, doneAt: $0.doneAt.map { SyncTime.string($0) })
            })
        }
        // All of them: the bar of every day since the start depends on the mood the day before.
        moods = data.moods.mapValues { Mood(mood: $0.mood) }
    }
}
