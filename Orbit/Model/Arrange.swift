import Foundation

/// The order of a day, and what dragging a task somewhere does to it. The Windows app does the same (arrange.ts).
/// Tasks with a start time sit where their time says. The others sit wherever they're put: their `order` is a
/// number on the same scale as minutes after midnight, so one can live between a 9:00 and a 10:00 task.
enum Arrange {
    /// Tasks nobody has moved come after everything timed, oldest first.
    private static let unmoved = 1e9

    static func sortKey(_ t: PlanTask) -> Double {
        if let start = t.startMinute { return Double(start) }
        return t.order ?? unmoved + t.createdAt.timeIntervalSince1970
    }

    static func ordering(_ a: PlanTask, _ b: PlanTask) -> Bool {
        let x = sortKey(a), y = sortKey(b)
        return x == y ? a.createdAt < b.createdAt : x < y
    }

    struct Spot: Equatable {
        var timeOfDay: TimeOfDay
        var startMinute: Int?
        var order: Double?
    }

    /// Where a task lands when it's dropped into `tod`, after the tasks in `before` and ahead of the ones in `after`.
    static func drop(_ task: PlanTask, into tod: TimeOfDay, before: [PlanTask], after: [PlanTask]) -> Spot {
        guard let start = task.startMinute, tod != .anytime else {
            let lo = before.last.map(sortKey), hi = after.first.map(sortKey)
            switch (lo, hi) {
            case (nil, nil): return Spot(timeOfDay: tod)
            case (nil, let hi?): return Spot(timeOfDay: tod, order: hi - 30)
            case (let lo?, nil): return Spot(timeOfDay: tod, order: lo + 30)
            case (let lo?, let hi?): return Spot(timeOfDay: tod, order: (lo + hi) / 2)
            }
        }
        let prev = before.last { $0.startMinute != nil }
        let next = after.first { $0.startMinute != nil }?.startMinute
        if TimeOfDay.from(minute: start) == tod, (prev?.startMinute ?? 0) <= start, start <= (next ?? 1440) {
            return Spot(timeOfDay: tod, startMinute: start)
        }
        var at: Int
        if let prev = prev, let from = prev.startMinute {
            at = from + prev.minutes
            if let next = next, at > next { at = Int((Double(from + next) / 2 / 5).rounded()) * 5 }
        } else if let next = next {
            at = next - task.minutes
        } else {
            at = tod.defaultStartMinute
        }
        let range = minutes(of: tod)
        return Spot(timeOfDay: tod, startMinute: max(range.lowerBound, min(range.upperBound, at)))
    }

    private static func minutes(of tod: TimeOfDay) -> ClosedRange<Int> {
        switch tod {
        case .anytime: return 0...1439
        case .morning: return 0...719
        case .afternoon: return 720...1019
        case .evening: return 1020...1439
        }
    }

    static func placed(_ task: PlanTask, at spot: Spot) -> PlanTask {
        var out = task
        out.timeOfDay = spot.timeOfDay
        out.startMinute = spot.startMinute
        out.order = spot.order
        return out
    }

    /// Whether a drop changes when the task happens, and not only its place among the others.
    static func changesTime(_ task: PlanTask, _ spot: Spot) -> Bool {
        task.timeOfDay != spot.timeOfDay || task.startMinute != spot.startMinute
    }

    /// The spot for a gap in a section that shows its routine first. A routine sorts among routine tasks, the rest among the rest.
    static func spot(for task: PlanTask, in tod: TimeOfDay, before: [PlanTask], after: [PlanTask], grouping: Bool) -> Spot {
        let lead = before.filter { $0.id != task.id }, trail = after.filter { $0.id != task.id }
        let folded = grouping && !Routines.split([task] + lead + trail).routine.isEmpty
        let same: (PlanTask) -> Bool = { !folded || Routines.isRoutine($0) == Routines.isRoutine(task) }
        return drop(task, into: tod, before: lead.filter(same), after: trail.filter(same))
    }
}

/// What was planned for the last two weeks and never got done, skipped or moved.
/// Routines don't count: they come back by themselves.
enum Leftovers {
    /// What can get in the way of a task. Claude reads the answer at night.
    static let inTheWay = ["Forgot", "Too big", "No energy", "Distracted", "Something came up"]

    /// The one leftover to ask about: from the newest day that has any, whatever was put off most. One question a day at most.
    static func askWhy(_ items: [Item], game: [String: JSONValue]) -> Item? {
        guard let newest = items.first?.key, !game.keys.contains(where: { $0.hasPrefix("block/\(newest)|") }) else { return nil }
        func moved(_ item: Item) -> Int { game["moved/\(item.task.id.uuidString)"]?.intValue ?? 0 }
        let day = items.filter { $0.key == newest }
        let most = day.map { moved($0) }.max() ?? 0
        return day.first { moved($0) == most }
    }

    static let lookBackDays = 14

    struct Item: Identifiable, Equatable {
        let task: PlanTask
        /// The day it was planned for.
        let key: String
        var id: UUID { task.id }
    }

    static func find(_ data: AppData, now: Date = Date()) -> [Item] {
        let today = Day.key(now), oldest = Day.key(Day.add(-lookBackDays, to: now))
        return data.tasks
            .filter { task in
                guard !task.isRepeating, let date = task.date, date < today, date >= oldest else { return false }
                return data.status[date]?[task.id.uuidString] == nil
            }
            .sorted { a, b in a.date == b.date ? Arrange.ordering(a, b) : (a.date ?? "") > (b.date ?? "") }
            .map { Item(task: $0, key: $0.date ?? today) }
    }

    /// The task on its new day. A time that has already gone by today is dropped, so it doesn't start out late.
    static func carried(_ task: PlanTask, to day: String, now: Date = Date()) -> PlanTask {
        var out = task
        out.date = day
        out.startDate = day
        out.order = nil
        if day == Day.key(now), let start = out.startMinute, start < Day.minuteOfDay(now) {
            out.startMinute = nil
            out.timeOfDay = .anytime
        }
        return out
    }
}

enum Tags {
    /// Tags as they're kept: trimmed, without "#", each one once.
    static func clean(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in tags {
            let words = raw.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "#" }
                .split(whereSeparator: { $0.isWhitespace })
            let tag = String(words.joined(separator: " ").prefix(30))
            if tag.isEmpty || !seen.insert(tag.lowercased()).inserted { continue }
            out.append(tag)
        }
        return out
    }

    /// Every tag keeps its own hue, worked out from its name, so it's the same on the PC.
    static func hue(_ tag: String) -> Int {
        tag.lowercased().unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 360 }
    }

    /// Every tag in use, the most used first.
    static func all(in data: AppData) -> [String] {
        var count: [String: (name: String, n: Int)] = [:]
        let used = data.tasks.flatMap { $0.tags ?? [] } + data.lists.flatMap { $0.items }.flatMap { $0.tags ?? [] }
        for tag in used { count[tag.lowercased(), default: (tag, 0)].n += 1 }
        return count.values.sorted { $0.n == $1.n ? $0.name.lowercased() < $1.name.lowercased() : $0.n > $1.n }.map { $0.name }
    }
}
