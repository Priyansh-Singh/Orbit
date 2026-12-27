import Foundation

/// What Orbit stores in the sync folder (Orbit.json).
struct SyncEnvelope: Codable {
    var format: Int
    var updatedAt: Date
    var deviceName: String
    var data: AppData
}

/// Merges two copies of the app's data.
///
/// With a `base` (the last copy both devices agreed on) this is a three-way merge:
/// a change made on only one device is kept, and when both devices changed the same
/// thing, this device's version wins (an edit always beats a delete).
/// Without a base it keeps everything from both copies.
/// Settings and dismissed tips belong to each device and are never merged.
enum SyncMerge {
    static let format = 1

    static func merge(base: AppData?, local: AppData, remote incoming: AppData) -> AppData {
        var remote = aligningDefaultList(incoming, to: local)
        let base = base.map { aligningDefaultList($0, to: local) }
        if base == nil {
            remote = dedupingRoutines(remote, against: local)
        }

        var out = local
        out.userName = local.userName.isEmpty ? remote.userName : mergeValue(base?.userName, local.userName, remote.userName)
        out.onboarded = local.onboarded || remote.onboarded
        out.tasks = mergeRecords(base: base?.tasks ?? [], local: local.tasks, remote: remote.tasks)
        out.status = unflatten(statuses: mergeDictionary(base: flatten(statuses: base?.status ?? [:]),
                                                         local: flatten(statuses: local.status),
                                                         remote: flatten(statuses: remote.status)))
        out.subtaskDone = unflatten(checks: mergeSet(base: flatten(checks: base?.subtaskDone ?? [:]),
                                                     local: flatten(checks: local.subtaskDone),
                                                     remote: flatten(checks: remote.subtaskDone)))
        out.lists = mergeLists(base: base?.lists ?? [], local: local.lists, remote: remote.lists)
        out.moods = mergeDictionary(base: base?.moods ?? [:], local: local.moods, remote: remote.moods)
        out.activeDays = mergeSet(base: Set(base?.activeDays ?? []), local: Set(local.activeDays), remote: Set(remote.activeDays)).sorted()
        out.unlockedMilestones = Set(local.unlockedMilestones).union(remote.unlockedMilestones).sorted()
        out.bestStreak = max(local.bestStreak, remote.bestStreak)
        if let base = base {
            out.totalCompleted = max(0, local.totalCompleted + remote.totalCompleted - base.totalCompleted)
        } else {
            out.totalCompleted = max(local.totalCompleted, remote.totalCompleted)
        }
        out.focusMinutes = mergeCounters(base: base?.focusMinutes, local: local.focusMinutes, remote: remote.focusMinutes)
        out.game = mergeDictionary(base: base?.game ?? [:], local: local.game, remote: remote.game)
        return out
    }

    /// The part of the data that's shared between devices (per-device fields reset).
    static func shared(_ data: AppData) -> AppData {
        var copy = data
        copy.settings = AppSettings()
        copy.dismissedTips = []
        return copy
    }

    // MARK: Building blocks

    static func mergeValue<T: Equatable>(_ base: T?, _ local: T, _ remote: T) -> T {
        if local == remote { return local }
        if let base = base, local == base { return remote }
        return local
    }

    static func mergeDictionary<K: Hashable, V: Equatable>(base: [K: V], local: [K: V], remote: [K: V]) -> [K: V] {
        var out: [K: V] = [:]
        for key in Set(base.keys).union(local.keys).union(remote.keys) {
            let b = base[key]
            let l = local[key]
            let r = remote[key]
            let chosen: V?
            if l == r {
                chosen = l
            } else if l == b {
                chosen = r
            } else if r == b {
                chosen = l
            } else {
                chosen = l ?? r
            }
            if let value = chosen { out[key] = value }
        }
        return out
    }

    static func mergeSet<T: Hashable>(base: Set<T>, local: Set<T>, remote: Set<T>) -> Set<T> {
        let removed = base.subtracting(local).union(base.subtracting(remote))
        return local.union(remote).subtracting(removed)
    }

    static func mergeRecords<T: Identifiable & Equatable>(base: [T], local: [T], remote: [T]) -> [T] {
        func index(_ items: [T]) -> [T.ID: T] {
            var out: [T.ID: T] = [:]
            for item in items where out[item.id] == nil { out[item.id] = item }
            return out
        }
        let merged = mergeDictionary(base: index(base), local: index(local), remote: index(remote))
        // The folder's order wins so every device converges on the same order (no endless rewrites).
        var seen = Set<T.ID>()
        var out: [T] = []
        for item in remote + local where !seen.contains(item.id) {
            seen.insert(item.id)
            if let value = merged[item.id] { out.append(value) }
        }
        return out
    }

    private struct PlacedItem: Identifiable, Equatable {
        let listId: UUID
        let item: TodoItem
        var id: UUID { item.id }
    }

    static func mergeLists(base: [TodoList], local: [TodoList], remote: [TodoList]) -> [TodoList] {
        func headers(_ lists: [TodoList]) -> [TodoList] {
            lists.map { list -> TodoList in
                var copy = list
                copy.items = []
                return copy
            }
        }
        func placed(_ lists: [TodoList]) -> [PlacedItem] {
            lists.flatMap { list in list.items.map { PlacedItem(listId: list.id, item: $0) } }
        }
        var out = mergeRecords(base: headers(base), local: headers(local), remote: headers(remote))
        for entry in mergeRecords(base: placed(base), local: placed(local), remote: placed(remote)) {
            if let index = out.firstIndex(where: { $0.id == entry.listId }) {
                out[index].items.append(entry.item)
            }
        }
        if !out.contains(where: { $0.isDefault }) {
            out.insert(TodoList(name: "To-do", emoji: "✅", isDefault: true), at: 0)
        }
        return out
    }

    static func mergeCounters(base: [String: Int]?, local: [String: Int], remote: [String: Int]) -> [String: Int] {
        var out: [String: Int] = [:]
        for key in Set(local.keys).union(remote.keys) {
            let l = local[key] ?? 0
            let r = remote[key] ?? 0
            let value: Int
            if let base = base {
                value = l + r - (base[key] ?? 0)
            } else {
                value = max(l, r)
            }
            if value > 0 { out[key] = value }
        }
        return out
    }

    // MARK: Flattening nested maps

    static func flatten(statuses: [String: [String: TaskStatus]]) -> [String: TaskStatus] {
        var out: [String: TaskStatus] = [:]
        for (day, entries) in statuses {
            for (taskId, status) in entries { out[day + "|" + taskId] = status }
        }
        return out
    }

    static func unflatten(statuses: [String: TaskStatus]) -> [String: [String: TaskStatus]] {
        var out: [String: [String: TaskStatus]] = [:]
        for (key, status) in statuses {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            out[parts[0], default: [:]][parts[1]] = status
        }
        return out
    }

    static func flatten(checks: [String: [String]]) -> Set<String> {
        var out = Set<String>()
        for (key, subtaskIds) in checks {
            for id in subtaskIds { out.insert(key + "|" + id) }
        }
        return out
    }

    static func unflatten(checks: Set<String>) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for entry in checks {
            guard let cut = entry.lastIndex(of: "|") else { continue }
            out[String(entry[..<cut]), default: []].append(String(entry[entry.index(after: cut)...]))
        }
        return out.mapValues { $0.sorted() }
    }

    // MARK: First-sync clean-up

    /// Every install starts with its own "To-do" list. Treat both as the same list.
    static func aligningDefaultList(_ data: AppData, to reference: AppData) -> AppData {
        guard let target = reference.lists.first(where: { $0.isDefault })?.id,
              let index = data.lists.firstIndex(where: { $0.isDefault }),
              data.lists[index].id != target else { return data }
        var copy = data
        copy.lists[index].id = target
        return copy
    }

    /// When two devices both went through onboarding, they have the same routines with different ids.
    /// Keep this device's copy and move the other device's check-offs onto it.
    static func dedupingRoutines(_ remote: AppData, against local: AppData) -> AppData {
        var mapping: [String: String] = [:]
        for task in remote.tasks where task.isRepeating {
            if let twin = local.tasks.first(where: {
                $0.isRepeating && $0.id != task.id && $0.title == task.title
                    && $0.timeOfDay == task.timeOfDay && Set($0.repeatDays) == Set(task.repeatDays)
            }) {
                mapping[task.id.uuidString] = twin.id.uuidString
            }
        }
        guard !mapping.isEmpty else { return remote }
        var copy = remote
        copy.tasks.removeAll { mapping[$0.id.uuidString] != nil }
        var status: [String: [String: TaskStatus]] = [:]
        for (day, entries) in remote.status {
            var moved: [String: TaskStatus] = [:]
            for (taskId, value) in entries { moved[mapping[taskId] ?? taskId] = value }
            status[day] = moved
        }
        copy.status = status
        copy.subtaskDone = remote.subtaskDone.filter { key, _ in
            let parts = key.split(separator: "|").map(String.init)
            return parts.count != 2 || mapping[parts[1]] == nil
        }
        return copy
    }
}
