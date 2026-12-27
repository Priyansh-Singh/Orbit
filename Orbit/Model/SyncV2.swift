import Foundation

// Sync format 2: one file per device, a time on every record, deletions written down.
// The rules are in docs/sync-v2.md. Pure Foundation, so the logic tests can run it.

// MARK: - JSON values

/// Any JSON value, so a record can be compared and saved without knowing its type.
enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let value = try? c.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? c.decode(Int.self) {
            self = .int(value)
        } else if let value = try? c.decode(Double.self) {
            self = .double(value)
        } else if let value = try? c.decode(String.self) {
            self = .string(value)
        } else if let value = try? c.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try c.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let value): try c.encode(value)
        case .int(let value): try c.encode(value)
        case .double(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }

    var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int(value)
        default: return nil
        }
    }
}

// MARK: - Times and coding

enum SyncTime {
    private static let withMillis: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func string(_ date: Date) -> String { withMillis.string(from: date) }

    static func date(_ text: String) -> Date? { withMillis.date(from: text) ?? plain.date(from: text) }

    /// Cut to whole milliseconds, the precision the files keep.
    static func rounded(_ date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded(.down) / 1000)
    }
}

enum SyncCoding {
    static func encoder(pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(SyncTime.string(date))
        }
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let text = try c.decode(String.self)
            guard let date = SyncTime.date(text) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not an ISO 8601 time: \(text)")
            }
            return date
        }
        return d
    }

    static func json<T: Encodable>(_ value: T) -> JSONValue {
        guard let raw = try? encoder().encode(value),
              let json = try? decoder().decode(JSONValue.self, from: raw) else { return .null }
        return json
    }

    static func value<T: Decodable>(_ type: T.Type, from json: JSONValue) -> T? {
        guard let raw = try? encoder().encode(json) else { return nil }
        return try? decoder().decode(T.self, from: raw)
    }
}

// MARK: - Files

/// One record in a device file: the latest change this device made to it.
struct SyncRecord: Codable, Equatable {
    var at: Date
    var value: JSONValue?
    var deleted: Bool?
    /// For a deletion: when the version it replaced was made.
    var seen: Date?

    init(at: Date, value: JSONValue) {
        self.at = at
        self.value = value
        deleted = nil
        seen = nil
    }

    init(deletedAt at: Date, seen: Date?) {
        self.at = at
        value = nil
        deleted = true
        self.seen = seen
    }

    var isDeleted: Bool { deleted == true }
}

struct SyncDeviceInfo: Codable, Equatable {
    var id: String
    var name: String
    var app: String
}

struct SyncDeviceFile: Codable, Equatable {
    var format: Int
    var device: SyncDeviceInfo
    var savedAt: Date
    var records: [String: SyncRecord]
}

/// What a folder holds, for the "this folder already has Orbit data" question.
struct FolderSnapshot {
    var deviceName: String
    var updatedAt: Date
    var data: AppData
}

/// Totals the local data matched after the last sync.
struct SyncTotals: Codable, Equatable {
    var completed: Int = 0
    var focus: [String: Int] = [:]
    var best: Int = 0
}

/// What a device keeps for itself, outside the sync folder.
struct SyncLocalState: Codable, Equatable {
    var deviceId: String
    /// Exactly what this device's file holds.
    var own: [String: SyncRecord] = [:]
    /// The merged records the local data matched after the last sync (counters aside).
    var lastMerged: [String: JSONValue] = [:]
    /// When each of those was made, for a deletion's `seen`.
    var lastMergedAt: [String: Date] = [:]
    var lastTotals = SyncTotals()

    init(deviceId: String) {
        self.deviceId = deviceId
    }
}

enum SyncConnectChoice {
    case useFolderCopy
    case mergeBoth
    case keepThisDevice
}

struct SyncCounters: Equatable {
    /// owner -> share
    var completed: [String: Int] = [:]
    /// day -> owner -> share
    var focus: [String: [String: Int]] = [:]
    /// owner -> best streak
    var best: [String: Int] = [:]

    var totalCompleted: Int { max(0, completed.values.reduce(0, +)) }

    var focusTotals: [String: Int] {
        var out: [String: Int] = [:]
        for (day, shares) in focus {
            let total = shares.values.reduce(0, +)
            if total > 0 { out[day] = total }
        }
        return out
    }

    var bestStreak: Int { best.values.max() ?? 0 }
}

struct SyncWinner {
    let device: String
    let record: SyncRecord
}

// MARK: - Sync format 2

enum SyncV2 {
    static let format = 2
    static let legacyId = "legacy"
    static let defaultListKey = "default"

    // MARK: Records

    private struct ListRecord: Codable {
        var id: UUID
        var name: String
        var emoji: String
        var templateId: String?
        var isDefault: Bool
        var order: Int
    }

    /// Every shared record of the data, by key. Counters and per-device settings are left out.
    static func flatten(_ data: AppData) -> [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        if !data.userName.isEmpty { out["profile/name"] = .string(data.userName) }
        if data.onboarded { out["profile/onboarded"] = .bool(true) }
        for task in data.tasks {
            out["task/" + task.id.uuidString] = SyncCoding.json(task)
        }
        for (day, entries) in data.status {
            for (taskId, status) in entries {
                out["status/\(day)|\(taskId)"] = .string(status.rawValue)
            }
        }
        for (key, subtaskIds) in data.subtaskDone {
            for subtaskId in subtaskIds {
                out["subtask/\(key)|\(subtaskId)"] = .bool(true)
            }
        }
        var usedDefault = false
        for (index, list) in data.lists.enumerated() {
            let listKey: String
            if list.isDefault && !usedDefault {
                listKey = defaultListKey
                usedDefault = true
            } else {
                listKey = list.id.uuidString
            }
            let record = ListRecord(id: list.id, name: list.name, emoji: list.emoji, templateId: list.templateId,
                                    isDefault: listKey == defaultListKey, order: index)
            out["list/" + listKey] = SyncCoding.json(record)
            for (position, item) in list.items.enumerated() {
                var value = SyncCoding.json(item)
                if case .object(var fields) = value {
                    fields["order"] = .int(position)
                    value = .object(fields)
                }
                out["item/\(listKey)/\(item.id.uuidString)"] = value
            }
        }
        for (day, mood) in data.moods {
            out["mood/" + day] = SyncCoding.json(mood)
        }
        for day in data.activeDays {
            out["active/" + day] = .bool(true)
        }
        for days in data.unlockedMilestones {
            out["milestone/\(days)"] = .bool(true)
        }
        for (key, value) in data.game { out[key] = value }
        return out
    }

    /// Builds the app's data from merged records. Settings and tips come from `template`, this device's own.
    static func materialize(values: [String: JSONValue], counters: SyncCounters, template: AppData) -> AppData {
        var out = AppData()
        out.settings = template.settings
        out.dismissedTips = template.dismissedTips
        if case .string(let name)? = values["profile/name"] { out.userName = name }
        out.onboarded = values["profile/onboarded"] == .bool(true) || template.onboarded

        var tasks: [PlanTask] = []
        var status: [String: [String: TaskStatus]] = [:]
        var checks: [String: [String]] = [:]
        var lists: [(key: String, record: ListRecord)] = []
        var items: [String: [(order: Int, item: TodoItem)]] = [:]
        var moods: [String: MoodEntry] = [:]
        var active: [String] = []
        var milestones: [Int] = []

        for (key, value) in values {
            let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let rest = parts[1]
            switch parts[0] {
            case "task":
                if let task = SyncCoding.value(PlanTask.self, from: value) { tasks.append(task) }
            case "status":
                let p = rest.split(separator: "|", maxSplits: 1).map(String.init)
                if p.count == 2, case .string(let raw) = value, let state = TaskStatus(rawValue: raw) {
                    status[p[0], default: [:]][p[1]] = state
                }
            case "subtask":
                let p = rest.split(separator: "|").map(String.init)
                if p.count == 3 { checks[p[0] + "|" + p[1], default: []].append(p[2]) }
            case "list":
                if let record = SyncCoding.value(ListRecord.self, from: value) { lists.append((key: rest, record: record)) }
            case "item":
                let p = rest.split(separator: "/", maxSplits: 1).map(String.init)
                if p.count == 2, let item = SyncCoding.value(TodoItem.self, from: value) {
                    var order = 0
                    if case .object(let fields) = value, let n = fields["order"]?.intValue { order = n }
                    items[p[0], default: []].append((order: order, item: item))
                }
            case "mood":
                if let mood = SyncCoding.value(MoodEntry.self, from: value) { moods[rest] = mood }
            case "active":
                active.append(rest)
            case "milestone":
                if let days = Int(rest) { milestones.append(days) }
            default:
                if GameRecords.isKey(key) { out.game[key] = value }
            }
        }

        out.tasks = tasks.sorted { a, b in
            a.createdAt != b.createdAt ? a.createdAt < b.createdAt : a.id.uuidString < b.id.uuidString
        }
        out.status = status
        out.subtaskDone = checks.mapValues { $0.sorted() }

        func sortedItems(_ key: String) -> [TodoItem] {
            (items[key] ?? []).sorted { a, b in
                if a.order != b.order { return a.order < b.order }
                if a.item.createdAt != b.item.createdAt { return a.item.createdAt < b.item.createdAt }
                return a.item.id.uuidString < b.item.id.uuidString
            }.map { $0.item }
        }

        var built: [TodoList] = []
        let orderedLists = lists.sorted { a, b in
            if a.record.order != b.record.order { return a.record.order < b.record.order }
            if a.record.name != b.record.name { return a.record.name < b.record.name }
            return a.key < b.key
        }
        for entry in orderedLists {
            built.append(TodoList(id: entry.record.id, name: entry.record.name, emoji: entry.record.emoji,
                                  templateId: entry.record.templateId, isDefault: entry.key == defaultListKey,
                                  items: sortedItems(entry.key)))
        }
        if !built.contains(where: { $0.isDefault }) {
            var fallback = template.lists.first(where: { $0.isDefault }) ?? TodoList(name: "To-do", emoji: "✅", isDefault: true)
            fallback.items = sortedItems(defaultListKey)
            built.insert(fallback, at: 0)
        }
        out.lists = built
        out.moods = moods
        out.activeDays = active.sorted()
        out.unlockedMilestones = milestones.sorted()
        out.totalCompleted = counters.totalCompleted
        out.focusMinutes = counters.focusTotals
        out.bestStreak = counters.bestStreak
        return out
    }

    // MARK: Merging

    /// Whether `a` wins over `b` when both changed the same record.
    static func beats(_ a: SyncWinner, _ b: SyncWinner) -> Bool {
        if a.record.at != b.record.at { return a.record.at > b.record.at }
        if a.record.isDeleted != b.record.isDeleted { return !a.record.isDeleted }
        return a.device > b.device
    }

    /// Newest change wins; an edit the deleting device never saw beats the deletion.
    static func pick(_ candidates: [SyncWinner]) -> SyncWinner? {
        guard var top = candidates.first else { return nil }
        for candidate in candidates.dropFirst() where beats(candidate, top) { top = candidate }
        guard top.record.isDeleted else { return top }
        var rescue: SyncWinner?
        for candidate in candidates where !candidate.record.isDeleted {
            if let seen = top.record.seen, candidate.record.at <= seen { continue }
            if let current = rescue, !beats(candidate, current) { continue }
            rescue = candidate
        }
        return rescue ?? top
    }

    static func winners(_ files: [SyncDeviceFile]) -> [String: SyncWinner] {
        var all: [String: [SyncWinner]] = [:]
        for file in files {
            for (key, record) in file.records {
                all[key, default: []].append(SyncWinner(device: file.device.id, record: record))
            }
        }
        var out: [String: SyncWinner] = [:]
        for (key, candidates) in all {
            if let winner = pick(candidates) { out[key] = winner }
        }
        return out
    }

    static func counters(_ winners: [String: SyncWinner]) -> SyncCounters {
        var out = SyncCounters()
        for (key, winner) in winners where key.hasPrefix("count/") && !winner.record.isDeleted {
            guard let n = winner.record.value?.intValue else { continue }
            let c = key.split(separator: "/").map(String.init)
            if c.count == 3 && c[1] == "completed" {
                out.completed[c[2]] = n
            } else if c.count == 3 && c[1] == "best" {
                out.best[c[2]] = n
            } else if c.count == 4 && c[1] == "focus" {
                out.focus[c[2], default: [:]][c[3]] = n
            }
        }
        return out
    }

    /// The merged state of some device files.
    static func view(_ files: [SyncDeviceFile], template: AppData) -> (data: AppData, values: [String: JSONValue], times: [String: Date]) {
        let all = winners(files)
        var values: [String: JSONValue] = [:]
        var times: [String: Date] = [:]
        for (key, winner) in all where !key.hasPrefix("count/") && !winner.record.isDeleted {
            if let value = winner.record.value {
                values[key] = value
                times[key] = winner.record.at
            }
        }
        let data = materialize(values: values, counters: counters(all), template: template)
        return (data, values, times)
    }

    static func ownFile(_ state: SyncLocalState, deviceName: String, app: String = "Orbit for iPhone", now: Date) -> SyncDeviceFile {
        SyncDeviceFile(format: format, device: SyncDeviceInfo(id: state.deviceId, name: deviceName, app: app),
                       savedAt: SyncTime.rounded(now), records: state.own)
    }

    // MARK: One round

    /// Records this device's changes since the last round, merges every file and returns the new local data.
    @discardableResult
    static func cycle(local: AppData, state: inout SyncLocalState, others: [SyncDeviceFile], now rawNow: Date) -> AppData {
        let now = SyncTime.rounded(rawNow)
        let me = state.deviceId
        let flat = flatten(local)

        for (key, value) in flat where state.lastMerged[key] != value {
            state.own[key] = SyncRecord(at: now, value: value)
        }
        for key in state.lastMerged.keys where flat[key] == nil {
            state.own[key] = SyncRecord(deletedAt: now, seen: state.lastMergedAt[key])
        }

        let completedDelta = local.totalCompleted - state.lastTotals.completed
        if completedDelta != 0 {
            bump(&state, key: "count/completed/\(me)", by: completedDelta, now: now)
        }
        for day in Set(local.focusMinutes.keys).union(state.lastTotals.focus.keys) {
            let delta = (local.focusMinutes[day] ?? 0) - (state.lastTotals.focus[day] ?? 0)
            if delta != 0 { bump(&state, key: "count/focus/\(day)/\(me)", by: delta, now: now) }
        }
        if local.bestStreak > state.lastTotals.best {
            let key = "count/best/\(me)"
            if local.bestStreak > (state.own[key]?.value?.intValue ?? 0) {
                state.own[key] = SyncRecord(at: now, value: .int(local.bestStreak))
            }
        }

        let files = others.filter { $0.device.id != me } + [ownFile(state, deviceName: "", now: now)]
        let merged = view(files, template: local)
        remember(merged.data, times: merged.times, in: &state, now: now)
        return merged.data
    }

    private static func bump(_ state: inout SyncLocalState, key: String, by delta: Int, now: Date) {
        let current = state.own[key]?.value?.intValue ?? 0
        state.own[key] = SyncRecord(at: now, value: .int(current + delta))
    }

    private static func remember(_ data: AppData, times: [String: Date], in state: inout SyncLocalState, now: Date) {
        let flat = flatten(data)
        state.lastMerged = flat
        var at: [String: Date] = [:]
        for key in flat.keys { at[key] = times[key] ?? now }
        state.lastMergedAt = at
        state.lastTotals = SyncTotals(completed: data.totalCompleted, focus: data.focusMinutes, best: data.bestStreak)
    }

    // MARK: Starting out

    /// Sets this device up for a folder that may already hold Orbit data. Returns the local data to sync with.
    static func connect(_ choice: SyncConnectChoice, local: AppData, state: inout SyncLocalState,
                        others: [SyncDeviceFile], now rawNow: Date) -> AppData {
        let now = SyncTime.rounded(rawNow)
        let me = state.deviceId
        state = SyncLocalState(deviceId: me)
        let folder = others.filter { $0.device.id != me }
        let existing = view(folder, template: local)

        switch choice {
        case .useFolderCopy:
            var data = existing.data
            data.onboarded = true
            remember(data, times: existing.times, in: &state, now: now)
            return data

        case .mergeBoth:
            // Nothing is remembered, so every local record becomes this device's own and both sets are kept.
            let data = SyncMerge.dedupingRoutines(local, against: existing.data)
            var focus: [String: Int] = [:]
            for day in Set(data.focusMinutes.keys).union(existing.data.focusMinutes.keys) {
                focus[day] = min(data.focusMinutes[day] ?? 0, existing.data.focusMinutes[day] ?? 0)
            }
            // Counting from the smaller total keeps the larger one, as version 1 did.
            state.lastTotals = SyncTotals(completed: min(data.totalCompleted, existing.data.totalCompleted), focus: focus, best: 0)
            return data

        case .keepThisDevice:
            let flat = flatten(local)
            for (key, at) in existing.times where flat[key] == nil {
                state.own[key] = SyncRecord(deletedAt: now, seen: at)
            }
            let shares = counters(winners(folder))
            let othersCompleted = shares.completed.filter { $0.key != me }.values.reduce(0, +)
            state.own["count/completed/\(me)"] = SyncRecord(at: now, value: .int(local.totalCompleted - othersCompleted))
            for day in Set(local.focusMinutes.keys).union(shares.focus.keys) {
                let othersOnDay = (shares.focus[day] ?? [:]).filter { $0.key != me }.values.reduce(0, +)
                let mine = (local.focusMinutes[day] ?? 0) - othersOnDay
                if mine != 0 { state.own["count/focus/\(day)/\(me)"] = SyncRecord(at: now, value: .int(mine)) }
            }
            state.lastTotals = SyncTotals(completed: local.totalCompleted, focus: local.focusMinutes, best: 0)
            return local
        }
    }

    /// The old shared `Orbit.json`, read as if it were one more device that never changes.
    static func legacyFile(_ envelope: SyncEnvelope) -> SyncDeviceFile {
        let at = SyncTime.rounded(envelope.updatedAt)
        var records: [String: SyncRecord] = [:]
        for (key, value) in flatten(envelope.data) {
            records[key] = SyncRecord(at: at, value: value)
        }
        if envelope.data.totalCompleted != 0 {
            records["count/completed/\(legacyId)"] = SyncRecord(at: at, value: .int(envelope.data.totalCompleted))
        }
        for (day, minutes) in envelope.data.focusMinutes where minutes != 0 {
            records["count/focus/\(day)/\(legacyId)"] = SyncRecord(at: at, value: .int(minutes))
        }
        if envelope.data.bestStreak > 0 {
            records["count/best/\(legacyId)"] = SyncRecord(at: at, value: .int(envelope.data.bestStreak))
        }
        return SyncDeviceFile(format: format,
                              device: SyncDeviceInfo(id: legacyId, name: envelope.deviceName, app: "Orbit 1"),
                              savedAt: at, records: records)
    }

    /// The first version 2 round on a device that synced with this folder under version 1.
    /// Folds `Orbit.json` in the version 1 way, then counts only what differs from it as this device's changes.
    static func upgrade(local: AppData, base: AppData?, envelope: SyncEnvelope, state: inout SyncLocalState, now rawNow: Date) -> AppData {
        let now = SyncTime.rounded(rawNow)
        state = SyncLocalState(deviceId: state.deviceId)
        let merged = SyncMerge.merge(base: base, local: local, remote: envelope.data)
        let legacy = view([legacyFile(envelope)], template: merged)
        remember(legacy.data, times: legacy.times, in: &state, now: now)
        return merged
    }
}
