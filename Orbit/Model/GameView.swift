import Foundation

// Points, goals and planets (docs/game.md). The rules themselves are in Resources/Game/game.js, the same file that the
// Windows app and Claude's planner skill go by. What's here is how its answers look, and what can be asked of it.

/// Everything the screens show about the game, worked out by the rules.
struct GameView: Decodable, Equatable {
    struct Score: Decodable, Equatable, Identifiable {
        let day: String
        let points: Int
        let count: Int
        let bar: Int
        /// How much of a good day it was: 0 to 1.5.
        let gain: Double
        let big: Bool
        let mode: String
        let resting: Bool
        var id: String { day }
        var isGood: Bool { gain >= 1 }
    }

    struct Hint: Decodable, Equatable {
        let say: String
        let task: String?
    }

    struct Challenge: Decodable, Equatable {
        let say: String
        let p: Int
        let task: String?
        let done: Bool
    }

    struct Today: Decodable, Equatable {
        let score: Score
        let why: String
        let by: String
        /// "Too much today" and "Give me more" were tapped.
        let cut: Bool
        let more: Bool
        let small: Hint?
        let challenge: Challenge?

        private enum Keys: String, CodingKey { case why, by, cut, more, small, challenge }
        init(from decoder: Decoder) throws {
            score = try Score(from: decoder)
            let c = try decoder.container(keyedBy: Keys.self)
            why = try c.decodeIfPresent(String.self, forKey: .why) ?? ""
            by = try c.decodeIfPresent(String.self, forKey: .by) ?? "app"
            cut = try c.decodeIfPresent(Bool.self, forKey: .cut) ?? false
            more = try c.decodeIfPresent(Bool.self, forKey: .more) ?? false
            small = try c.decodeIfPresent(Hint.self, forKey: .small)
            challenge = try c.decodeIfPresent(Challenge.self, forKey: .challenge)
        }
    }

    struct Level: Decodable, Equatable {
        let n: Int
        let have: Double
        let need: Double
        var left: Double { max(0, need - have) }
    }

    /// What a task is worth, who says so, and why.
    struct Price: Decodable, Equatable {
        let p: Int
        let by: String
        let why: String
        /// Nobody who knows better has looked at it yet.
        let rough: Bool
        /// Fills the whole day: a good day and a half by itself.
        let big: Bool
        let couldFill: Bool?
    }

    struct Paid: Decodable, Equatable {
        let p: Int
        let felt: Int?
        /// The share of the work that was done, for something that isn't finished.
        let part: Double?
        let half: Bool?
        let big: Bool?
    }

    struct Idea: Decodable, Equatable, Identifiable {
        let id: String
        let say: String
        /// "taken", "skipped" or nothing yet.
        let state: String?
        let add: [String: JSONValue]?
        let change: [String: JSONValue]?
    }

    struct CheckIn: Decodable, Equatable {
        let day: String
        let text: String
        /// usual, gentle, care, or plain when it's only numbers from the app.
        let kind: String
        let ideas: [Idea]
    }

    struct News: Decodable, Equatable, Identifiable {
        let key: String
        /// level, stage or done
        let type: String
        let n: Int?
        let goal: String?
        var id: String { key }
    }

    struct Rest: Decodable, Equatable {
        let from: String
        let to: String?
    }

    let start: String
    let today: Today
    /// The last 28 days, oldest first.
    let days: [Score]
    let level: Level
    /// Probes waiting to be sent.
    let probes: [String]
    let planets: [GamePlanet]
    let moons: [GameGoal]
    let comets: [GameGoal]
    let prices: [String: Price]
    /// What each finished task paid, by "<day>|<task>".
    let paid: [String: Paid]
    /// Upcoming things that only have a rough price.
    let unpriced: [String]
    let checkIn: CheckIn?
    let news: [News]
    let rest: Rest?

    func price(of id: UUID) -> Price? { prices[id.uuidString] }
    func paid(for id: UUID, on day: String) -> Paid? { paid["\(day)|\(id.uuidString)"] }

    func goal(_ id: String?) -> GameGoal? {
        guard let id = id else { return nil }
        return planets.first { $0.id == id }?.goal ?? moons.first { $0.id == id } ?? comets.first { $0.id == id }
    }

    /// The goals a task can be for: what's growing now with its big steps, other moons, and this week's comets.
    var openGoals: [GameGoal] {
        let on = planets.map { $0.goal }.filter { $0.isOn }
        let ids = Set(on.map { $0.id })
        return on.flatMap { planet in [planet] + moons.filter { $0.of == planet.id && $0.isOn } }
            + moons.filter { $0.isOn && !($0.of.map { ids.contains($0) } ?? false) }
            + comets.filter { $0.isOn }
    }
}

struct GameGoal: Decodable, Equatable, Identifiable {
    struct Judged: Decodable, Equatable {
        let by: String
        let why: String
        let day: String
    }

    let id: String
    let title: String
    let emoji: String
    /// planet, moon or comet
    let kind: String
    /// finish, count or habit
    let measure: String
    let made: String
    let due: String?
    /// on, done, asleep or flown
    let state: String
    let ended: String?
    /// 0 to 100
    let progress: Double
    let judged: Judged?
    let hours: Double
    /// Hours left at your real speed, and when that would be.
    let left: Double?
    let from: String?
    let to: String?
    let late: Bool
    let worked: Int
    let last: String?
    let count: Int?
    let target: Int?
    let unit: String?
    let per: Int?
    /// The planet it's a step of, and how much of the whole it is.
    let of: String?
    let share: Double?
    let tasks: [String]

    var isOn: Bool { state == "on" }
    var isDone: Bool { state == "done" }
    var isAsleep: Bool { state == "asleep" }
    var name: String { "\(emoji) \(title)" }
}

/// Something a probe found. It goes to the planet's page just like this.
struct GameFind: Codable, Equatable {
    let k: String
    let d: [Double]
    let n: Int
    let s: Int
    let a: Double
    let p: String?
    let z: Int?
    let at: Int
    let day: String
    let from: String?
}

struct GamePlanet: Decodable, Equatable, Identifiable {
    let goal: GameGoal
    let word: String
    let name: String
    let world: String
    /// Nobody knows what it is until First water.
    let secret: Bool
    /// 1 (Dust) to 8 (Finished)
    let stage: Int
    let stages: [String]
    /// What brings the next stage.
    let next: String
    /// How far the drawing is, 0 to 100.
    let grown: Double
    let quiet: Bool
    let finds: [GameFind]
    let moons: [String]

    var id: String { goal.id }
    /// "a garden world"
    var kind: String { "\("aeiou".contains(world.lowercased().first ?? "g") ? "an" : "a") \(world.lowercased()) world" }

    private enum Keys: String, CodingKey { case word, name, world, secret, stage, stages, next, grown, quiet, finds, moons }
    init(from decoder: Decoder) throws {
        goal = try GameGoal(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        word = try c.decode(String.self, forKey: .word)
        name = try c.decode(String.self, forKey: .name)
        world = try c.decode(String.self, forKey: .world)
        secret = try c.decode(Bool.self, forKey: .secret)
        stage = try c.decode(Int.self, forKey: .stage)
        stages = try c.decode([String].self, forKey: .stages)
        next = try c.decode(String.self, forKey: .next)
        grown = try c.decode(Double.self, forKey: .grown)
        quiet = try c.decode(Bool.self, forKey: .quiet)
        finds = try c.decode([GameFind].self, forKey: .finds)
        moons = try c.decode([String].self, forKey: .moons)
    }
}

/// The things that can be found, by kind: a short name, a name for each of its three sizes, and 1 if it hangs in the sky.
struct FindName: Decodable {
    let sizes: [String]
    let isSky: Bool
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        _ = try c.decode(String.self)
        sizes = [try c.decode(String.self), try c.decode(String.self), try c.decode(String.self)]
        isSky = try c.decode(Int.self) == 1
    }
}

// MARK: - What you can do

/// One thing the person does in the game. The rules turn it into records (Action in rules.ts).
enum GameAction {
    case felt(day: String, id: UUID, harder: Bool)
    case part(day: String, id: UUID, share: Double, said: String)
    case unpart(day: String, id: UUID)
    case cut(day: String)
    case more(day: String)
    case challenge(day: String, done: Bool)
    case finish(goal: String, day: String)
    case sleep(goal: String, day: String)
    case wake(goal: String, day: String)
    case forget(goal: String)
    case link(task: UUID, goal: String?)
    case tally(goal: String, day: String)
    case untally(goal: String)
    case far(goal: String, done: Int, day: String)
    case send(probe: String, goal: String, find: JSONValue, day: String, at: Int)
    case rest(from: String, to: String?)
    case back(day: String)
    case idea(day: String, id: String, taken: Bool)
    case seen([String])
    case price(id: UUID, points: Int, why: String, big: Bool, by: String)
    case block(day: String, id: UUID, why: String)

    var json: JSONValue {
        func make(_ name: String, _ fields: [String: JSONValue?]) -> JSONValue {
            var out: [String: JSONValue] = ["do": .string(name)]
            for (key, value) in fields { if let value = value { out[key] = value } }
            return .object(out)
        }
        switch self {
        case .felt(let day, let id, let harder): return make("felt", ["day": .string(day), "id": .string(id.uuidString), "v": .int(harder ? 1 : -1)])
        case .part(let day, let id, let share, let said): return make("part", ["day": .string(day), "id": .string(id.uuidString), "share": .double(share), "said": .string(said)])
        case .unpart(let day, let id): return make("unpart", ["day": .string(day), "id": .string(id.uuidString)])
        case .cut(let day): return make("cut", ["day": .string(day)])
        case .more(let day): return make("more", ["day": .string(day)])
        case .challenge(let day, let done): return make("challenge", ["day": .string(day), "done": .bool(done)])
        case .finish(let goal, let day): return make("end", ["id": .string(goal), "how": .string("done"), "day": .string(day)])
        case .sleep(let goal, let day): return make("end", ["id": .string(goal), "how": .string("asleep"), "day": .string(day)])
        case .wake(let goal, let day): return make("wake", ["id": .string(goal), "day": .string(day)])
        case .forget(let goal): return make("forget", ["id": .string(goal)])
        case .link(let task, let goal): return make("link", ["task": .string(task.uuidString), "goal": goal.map { JSONValue.string($0) } ?? JSONValue.null])
        case .tally(let goal, let day): return make("tally", ["goal": .string(goal), "id": .string(UUID().uuidString), "day": .string(day)])
        case .untally(let goal): return make("untally", ["goal": .string(goal)])
        case .far(let goal, let done, let day): return make("far", ["goal": .string(goal), "done": .int(done), "by": .string("you"), "day": .string(day)])
        case .send(let probe, let goal, let find, let day, let at): return make("send", ["probe": .string(probe), "goal": .string(goal), "find": find, "day": .string(day), "at": .int(at)])
        case .rest(let from, let to): return make("rest", ["from": .string(from), "to": to.map { JSONValue.string($0) }])
        case .back(let day): return make("back", ["day": .string(day)])
        case .idea(let day, let id, let taken): return make("idea", ["day": .string(day), "id": .string(id), "v": .string(taken ? "taken" : "skipped")])
        case .seen(let keys): return make("seen", ["keys": .array(keys.map { JSONValue.string($0) })])
        case .price(let id, let points, let why, let big, let by): return make("price", ["id": .string(id.uuidString), "p": .int(points), "by": .string(by), "why": .string(why), "big": big ? JSONValue.bool(true) : nil])
        case .block(let day, let id, let why): return make("block", ["day": .string(day), "id": .string(id.uuidString), "v": .string(why)])
        }
    }
}

// MARK: - Records

enum GameRecords {
    /// The kinds of record the game keeps (RECORDS in rules.ts). They live in AppData.game under their sync key.
    private static let kinds: Set<String> = ["game", "type", "price", "earn", "bar", "cut", "more", "goal", "end", "far", "link", "tally", "level", "stage", "probe", "seen", "rest", "note", "idea", "moved", "guide", "block", "time"]

    static func isKey(_ key: String) -> Bool {
        guard let slash = key.firstIndex(of: "/") else { return false }
        return kinds.contains(String(key[..<slash]))
    }

    /// Whether a day is part of a break.
    static func breaks(_ game: [String: JSONValue]) -> (String) -> Bool {
        let all: [(from: String, to: String?)] = game.compactMap { key, value in
            guard key.hasPrefix("rest/") else { return nil }
            var to: String?
            if case .object(let fields) = value, case .string(let day)? = fields["to"] { to = day }
            return (from: String(key.dropFirst(5)), to: to)
        }
        return { day in all.contains { day >= $0.from && ($0.to.map { to in day <= to } ?? true) } }
    }
}

extension JSONValue {
    var text: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var isTrue: Bool { self == .bool(true) }
}
