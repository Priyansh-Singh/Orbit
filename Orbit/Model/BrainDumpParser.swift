import Foundation

/// A tiny step, with how long it takes when Gemini guessed that.
struct PlannedStep: Hashable {
    var title: String
    var minutes: Int? = nil
    var subtask: Subtask { Subtask(title: title, minutes: minutes) }
}

struct ParsedTask: Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var emoji: String
    var timeOfDay: TimeOfDay
    var startMinute: Int?
    var minutes: Int
    var priority: Priority
    var dayOffset: Int
    var include: Bool = true
    /// Tiny steps, when Gemini suggested some.
    var steps: [PlannedStep] = []
    var tags: [String] = []
}

enum PlannerMode: String, CaseIterable, Identifiable {
    case organize, prioritize, planDay
    var id: String { rawValue }

    var title: String {
        switch self {
        case .organize: return "Organize my thoughts"
        case .prioritize: return "Prioritize my to-dos"
        case .planDay: return "Plan my day"
        }
    }

    var emoji: String {
        switch self {
        case .organize: return "🧠"
        case .prioritize: return "✅"
        case .planDay: return "📅"
        }
    }

    var prompt: String {
        switch self {
        case .organize: return "Dump everything on your mind…"
        case .prioritize: return "List your to-dos, add 'urgent' or 'no rush'…"
        case .planDay: return "What do you want to get done today?"
        }
    }
}

/// Turns a messy brain dump ("call mom, gym at 6pm, finish report asap and pay rent tomorrow")
/// into structured tasks. Pure Foundation, no network.
enum BrainDumpParser {

    static func parse(_ text: String, mode: PlannerMode = .organize, now: Date = Date(), calendar: Calendar = .current) -> [ParsedTask] {
        var seen = Set<String>()
        var result: [ParsedTask] = []
        for fragment in split(text) {
            guard let task = parseFragment(fragment, now: now, calendar: calendar) else { continue }
            let key = task.title.lowercased()
            if seen.contains(key) { continue }
            seen.insert(key)
            result.append(task)
        }
        switch mode {
        case .organize:
            return result
        case .prioritize:
            return prioritized(result)
        case .planDay:
            return schedule(prioritized(result), now: now, calendar: calendar)
        }
    }

    // MARK: Photos

    /// Lines read from a photo of a list: without bullets and empty boxes, and without what's already ticked off.
    static func tidy(photoLines: [String]) -> [String] {
        photoLines.compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.range(of: "^(\\[\\s*[xX✓✔]\\s*\\]|[☑☒✓✔✅])", options: .regularExpression) != nil { return nil }
            // An empty box or circle is often read as the letter O.
            let text = replacing(line, pattern: "^(\\[\\s*\\]|[□☐◻▢○◯•·*\\-–—]|[O0](?=\\s))\\s*", with: "")
            return text.count >= 2 ? text : nil
        }
    }

    // MARK: Splitting

    static func split(_ text: String) -> [String] {
        var s = text.replacingOccurrences(of: "\r", with: "\n")
        s = replacing(s, pattern: "\\b([ap])\\.m\\.?", with: "$1m")
        for bullet in ["•", "·", "▪", "‣", "◦", "→"] {
            s = s.replacingOccurrences(of: bullet, with: "\n")
        }
        for sep in [". ", "! ", "? ", ";", ","] {
            s = s.replacingOccurrences(of: sep, with: "\n")
        }
        s = replacing(s, pattern: "\\s+(and then|and also|after that|then|also|plus)\\s+", with: "\n")

        var parts: [String] = []
        for line in s.components(separatedBy: "\n") {
            var l = line.trimmingCharacters(in: .whitespacesAndNewlines)
            l = replacing(l, pattern: "^([-*+]|\\d{1,2}[.)])\\s*", with: "")
            l = l.trimmingCharacters(in: CharacterSet(charactersIn: " .!?-–—"))
            if l.isEmpty { continue }
            parts.append(contentsOf: splitOnAnd(l))
        }
        return parts
    }

    private static func splitOnAnd(_ line: String) -> [String] {
        let pieces = replacing(line, pattern: "\\s+and\\s+", with: "\u{1F}").components(separatedBy: "\u{1F}")
        if pieces.count < 2 { return [line] }
        let ok = pieces.allSatisfy { $0.split(separator: " ").count >= 2 }
        return ok ? pieces.map { $0.trimmingCharacters(in: .whitespaces) } : [line]
    }

    // MARK: Fragment parsing

    static func parseFragment(_ raw: String, now: Date, calendar: Calendar) -> ParsedTask? {
        var s = " " + raw + " "
        var dayOffset = 0
        var tod: TimeOfDay?
        var start: Int?
        var minutes: Int?
        var priority: Priority = .none

        // Day
        if extract("\\b(tomorrow|tmrw|tmr)\\b", from: &s) != nil {
            dayOffset = 1
        } else if let g = extract("\\b(?:on\\s+|next\\s+)?(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\\b", from: &s) {
            dayOffset = offset(toWeekdayNamed: g[1].lowercased(), from: now, calendar: calendar)
        }
        if extract("\\btonight\\b", from: &s) != nil { tod = .evening }
        _ = extract("\\btoday\\b", from: &s)

        // Durations
        if let g = extract("\\b(?:for\\s+)?(\\d+(?:\\.\\d+)?)\\s*(?:h|hr|hrs|hour|hours)\\b", from: &s) {
            minutes = Int(((Double(g[1]) ?? 1) * 60).rounded())
        } else if let g = extract("\\b(?:for\\s+)?(\\d+)\\s*(?:m|min|mins|minute|minutes)\\b", from: &s) {
            minutes = Int(g[1])
        } else if extract("\\b(?:for\\s+)?(?:half\\s+an\\s+hour|half\\s+hour)\\b", from: &s) != nil {
            minutes = 30
        } else if extract("\\b(?:for\\s+)?(?:an|one)\\s+hour\\b", from: &s) != nil {
            minutes = 60
        }

        // Explicit times
        if let g = extract("\\b(?:at|by|around|@|from)?\\s*(\\d{1,2})(?:[:.](\\d{2}))?\\s*(am|pm)\\b", from: &s) {
            var h = Int(g[1]) ?? 0
            let m = Int(g[2]) ?? 0
            let pm = g[3].lowercased() == "pm"
            if h == 12 { h = pm ? 12 : 0 } else if pm { h += 12 }
            if h < 24 && m < 60 { start = h * 60 + m }
        } else if let g = extract("\\b(?:at|by|around|@|from)?\\s*([01]?\\d|2[0-3])[:.]([0-5]\\d)\\b", from: &s) {
            start = (Int(g[1]) ?? 0) * 60 + (Int(g[2]) ?? 0)
        } else if let g = extract("\\b(?:at|around|@)\\s+(\\d{1,2})\\b(?!\\s*(?:min|mins|minutes|m|h|hr|hrs|hours?)\\b)", from: &s) {
            var h = Int(g[1]) ?? 0
            if h >= 1 && h <= 6 { h += 12 }
            if h < 24 { start = h * 60 }
        } else if extract("\\b(?:at\\s+)?(noon|midday)\\b", from: &s) != nil {
            start = 12 * 60
        }

        // Time-of-day words
        if extract("\\b(?:this\\s+|in\\s+the\\s+)?evening\\b|\\bafter\\s+work\\b|\\bbefore\\s+bed\\b|\\bat\\s+night\\b", from: &s) != nil {
            tod = .evening
        } else if extract("\\b(?:this\\s+|in\\s+the\\s+)?afternoon\\b|\\bafter\\s+lunch\\b", from: &s) != nil {
            tod = .afternoon
        } else if extract("\\b(?:this\\s+|in\\s+the\\s+)?morning\\b|\\bfirst\\s+thing\\b|\\bbefore\\s+work\\b", from: &s) != nil {
            tod = .morning
        }

        // Priority
        var isHigh = extract("!{2,}", from: &s) != nil
        if extract("\\b(urgent|urgently|asap|important|high\\s+priority|top\\s+priority|critical)\\b", from: &s) != nil {
            isHigh = true
        }
        if isHigh {
            priority = .high
        } else if extract("\\b(low\\s+priority|whenever|someday|eventually|no\\s+rush|if\\s+i\\s+have\\s+time|optional)\\b", from: &s) != nil {
            priority = .low
        } else if extract("\\b(medium\\s+priority|soon)\\b", from: &s) != nil {
            priority = .medium
        }

        let title = cleanTitle(s)
        guard title.count >= 2 else { return nil }

        if tod == nil {
            if let st = start {
                tod = TimeOfDay.from(minute: st)
            } else {
                let lower = title.lowercased()
                if lower.contains("breakfast") { tod = .morning }
                else if lower.contains("lunch") { tod = .afternoon }
                else if lower.contains("dinner") || lower.contains("bed") { tod = .evening }
            }
        }
        if let st = start { tod = TimeOfDay.from(minute: st) }

        let isQuick = title.lowercased().contains("quick")
        let finalMinutes = max(1, min(600, minutes ?? (isQuick ? 10 : EmojiGuesser.minutes(for: title))))

        return ParsedTask(title: title,
                          emoji: EmojiGuesser.emoji(for: title),
                          timeOfDay: tod ?? .anytime,
                          startMinute: start,
                          minutes: finalMinutes,
                          priority: priority,
                          dayOffset: dayOffset)
    }

    // MARK: Ordering & scheduling

    static func prioritized(_ tasks: [ParsedTask]) -> [ParsedTask] {
        tasks.enumerated()
            .sorted { a, b in
                a.element.priority.rank == b.element.priority.rank ? a.offset < b.offset : a.element.priority.rank < b.element.priority.rank
            }
            .map { $0.element }
    }

    /// Gives untimed tasks for today a slot, starting at the next quarter hour.
    static func schedule(_ tasks: [ParsedTask], now: Date, calendar: Calendar) -> [ParsedTask] {
        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        var cursor = roundUp(nowMinute + 5, to: 15)
        let dayEnd = 22 * 60 + 30
        let busy: [(Int, Int)] = tasks.compactMap { t in
            guard t.dayOffset == 0, let s = t.startMinute else { return nil }
            return (s, s + t.minutes)
        }
        var out = tasks
        for i in out.indices where out[i].dayOffset == 0 && out[i].startMinute == nil {
            var placed = false
            var guardCount = 0
            while !placed && guardCount < 50 {
                guardCount += 1
                let end = cursor + out[i].minutes
                if end > dayEnd { break }
                if let clash = busy.first(where: { $0.0 < end && cursor < $0.1 }) {
                    cursor = roundUp(clash.1 + 5, to: 5)
                    continue
                }
                out[i].startMinute = cursor
                out[i].timeOfDay = TimeOfDay.from(minute: cursor)
                cursor = roundUp(end + 5, to: 5)
                placed = true
            }
        }
        return out.enumerated()
            .sorted { a, b in
                let ka = (a.element.dayOffset, a.element.startMinute ?? 10_000, a.offset)
                let kb = (b.element.dayOffset, b.element.startMinute ?? 10_000, b.offset)
                return ka < kb
            }
            .map { $0.element }
    }

    // MARK: Helpers

    private static func roundUp(_ value: Int, to step: Int) -> Int {
        ((value + step - 1) / step) * step
    }

    private static func offset(toWeekdayNamed name: String, from now: Date, calendar: Calendar) -> Int {
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        guard let index = names.firstIndex(of: name) else { return 0 }
        let target = index + 1
        let today = calendar.component(.weekday, from: now)
        return (target - today + 7) % 7
    }

    private static let fillerPrefixes = [
        "i need to ", "i have to ", "i've got to ", "i gotta ", "i should ", "i must ", "i want to ", "i'd like to ",
        "i will ", "i'll ", "need to ", "have to ", "got to ", "gotta ", "should ", "must ", "remember to ",
        "don't forget to ", "dont forget to ", "want to ", "try to ", "please ", "also ", "and ", "then ", "to ",
        "maybe ", "probably ",
    ]

    private static let danglingSuffixes = [" at", " by", " on", " for", " in the", " in", " this", " the", " from", " around", " and", " to", " until", " before", " after"]

    static func cleanTitle(_ raw: String) -> String {
        var t = raw.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:-–—!?()"))
        var changed = true
        while changed {
            changed = false
            let lower = t.lowercased()
            for p in fillerPrefixes where lower.hasPrefix(p) {
                t = String(t.dropFirst(p.count))
                changed = true
                break
            }
            let lower2 = t.lowercased()
            for s in danglingSuffixes where lower2.hasSuffix(s) {
                t = String(t.dropLast(s.count))
                changed = true
                break
            }
            t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:-–—!?()"))
        }
        guard let first = t.first else { return "" }
        return first.uppercased() + t.dropFirst()
    }

    @discardableResult
    static func extract(_ pattern: String, from s: inout String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let full = NSRange(s.startIndex..<s.endIndex, in: s)
        guard let m = re.firstMatch(in: s, options: [], range: full), let whole = Range(m.range, in: s) else { return nil }
        var groups: [String] = []
        for i in 0..<m.numberOfRanges {
            if let r = Range(m.range(at: i), in: s) {
                groups.append(String(s[r]))
            } else {
                groups.append("")
            }
        }
        s.replaceSubrange(whole, with: " ")
        return groups
    }

    static func replacing(_ s: String, pattern: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return s }
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        return re.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: template)
    }
}
