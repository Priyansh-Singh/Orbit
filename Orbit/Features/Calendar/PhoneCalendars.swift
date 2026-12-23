import Foundation
import SwiftUI
import EventKit
import UIKit

/// The calendars and reminders already on this iPhone: iCloud, Google, Outlook and whatever else is in its Calendar app.
/// Orbit only reads them, and nothing of them is synced.
@MainActor
final class PhoneCalendars: ObservableObject {
    static let shared = PhoneCalendars()

    enum Access { case unasked, granted, denied }

    struct Calendar: Identifiable, Hashable {
        let id: String
        let title: String
        let account: String
        let color: Int
    }

    /// Whether events show in the plan. Off until it's turned on, so nobody is asked for access out of the blue.
    @Published private(set) var isOn: Bool
    @Published private(set) var calendars: [Calendar] = []
    /// Calendars that are left out.
    @Published private(set) var hidden: Set<String>
    /// Events that were hidden or turned into a task.
    private var hiddenEvents: [String]
    private var broughtIn: Set<String>
    private var months: [String: [CalendarEvent]] = [:]
    private let store = EKEventStore()
    private let defaults = UserDefaults.standard

    private init() {
        hidden = Set(defaults.stringArray(forKey: "calendars.hidden") ?? [])
        hiddenEvents = defaults.stringArray(forKey: "calendars.hiddenEvents") ?? []
        broughtIn = Set(defaults.stringArray(forKey: "reminders.broughtIn") ?? [])
        isOn = Demo.isActive ? Demo.name.hasPrefix("cal") : defaults.bool(forKey: "calendars.on")
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.reload()
                WidgetBridge.publishSoon()
            }
        }
        if isOn { reload() }
    }

    // MARK: Access

    static func access(to type: EKEntityType) -> Access {
        let status = EKEventStore.authorizationStatus(for: type)
        if #available(iOS 17.0, *) {
            if status == .fullAccess { return .granted }
        } else if status == .authorized {
            return .granted
        }
        return status == .notDetermined ? .unasked : .denied
    }

    private func ask(for type: EKEntityType) async -> Bool {
        if Self.access(to: type) == .granted { return true }
        if #available(iOS 17.0, *) {
            return (try? await (type == .event ? store.requestFullAccessToEvents() : store.requestFullAccessToReminders())) ?? false
        }
        return (try? await store.requestAccess(to: type)) ?? false
    }

    // MARK: Events

    /// Asks for access the first time. Returns whether events show now.
    func turnOn() async -> Bool {
        let granted = await ask(for: .event)
        isOn = granted
        defaults.set(granted, forKey: "calendars.on")
        // A new store sees nothing until it's refreshed after access is granted.
        store.reset()
        reload()
        WidgetBridge.publishSoon()
        return granted
    }

    func turnOff() {
        isOn = false
        defaults.set(false, forKey: "calendars.on")
        reload()
        WidgetBridge.publishSoon()
    }

    func show(_ calendar: Calendar, _ on: Bool) {
        if on { hidden.remove(calendar.id) } else { hidden.insert(calendar.id) }
        defaults.set(Array(hidden), forKey: "calendars.hidden")
        months = [:]
        WidgetBridge.publishSoon()
    }

    func hide(_ event: CalendarEvent) {
        hiddenEvents = Array((hiddenEvents + [event.id]).suffix(500))
        defaults.set(hiddenEvents, forKey: "calendars.hiddenEvents")
        objectWillChange.send()
        WidgetBridge.publishSoon()
    }

    /// Back to how it was before the first use.
    func forgetEverything() {
        for key in ["calendars.on", "calendars.hidden", "calendars.hiddenEvents", "reminders.broughtIn"] { defaults.removeObject(forKey: key) }
        hidden = []
        hiddenEvents = []
        broughtIn = []
        turnOff()
    }

    func events(on day: Date) -> [DayEvent] {
        guard isOn else { return [] }
        if Demo.isActive { return DayEvent.on(day, from: Demo.events()) }
        let cal = Foundation.Calendar.current
        let c = cal.dateComponents([.year, .month], from: day)
        let key = "\(c.year ?? 0)-\(c.month ?? 0)"
        if months[key] == nil { months[key] = fetch(month: cal.date(from: c) ?? day) }
        let gone = Set(hiddenEvents)
        return DayEvent.on(day, from: (months[key] ?? []).filter { !gone.contains($0.id) })
    }

    private func reload() {
        months = [:]
        calendars = isOn && !Demo.isActive && Self.access(to: .event) == .granted
            ? store.calendars(for: .event)
                .map { Calendar(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", color: Self.rgb($0.cgColor)) }
                .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
            : Demo.isActive ? Demo.calendars : []
        objectWillChange.send()
    }

    /// A month at a time, with a day to spare on each side.
    private func fetch(month start: Date) -> [CalendarEvent] {
        guard Self.access(to: .event) == .granted else { return [] }
        let cal = Foundation.Calendar.current
        let shown = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        guard !shown.isEmpty,
              let from = cal.date(byAdding: .day, value: -1, to: start),
              let next = cal.date(byAdding: .month, value: 1, to: start),
              let to = cal.date(byAdding: .day, value: 1, to: next) else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: shown)).compactMap { e in
            guard let start = e.startDate, let end = e.endDate, e.status != .canceled else { return nil }
            // An invitation that was declined isn't something you're going to.
            if e.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) == true { return nil }
            let title = (e.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let place = (e.location ?? "").split(separator: "\n").joined(separator: ", ")
            return CalendarEvent(id: "\(e.calendarItemIdentifier)|\(Int(start.timeIntervalSince1970))",
                                 title: title.isEmpty ? "Busy" : title,
                                 place: place.isEmpty ? nil : place,
                                 allDay: e.isAllDay,
                                 start: start,
                                 end: end,
                                 color: Self.rgb(e.calendar?.cgColor),
                                 calendar: e.calendar?.title ?? "")
        }
    }

    private static func rgb(_ color: CGColor?) -> Int {
        guard let color = color else { return 0xCBC6D6 }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(cgColor: color).getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0xCBC6D6 }
        func byte(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }

    // MARK: Reminders

    /// Every reminder that isn't done yet, or nothing if access was refused.
    func reminders() async -> [PhoneReminder]? {
        if Demo.isActive { return Demo.reminders }
        guard await ask(for: .reminder) else { return nil }
        store.reset()
        let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { done in
            store.fetchReminders(matching: open) { found in
                done.resume(returning: (found ?? []).compactMap { r in
                    let title = (r.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return nil }
                    return PhoneReminder(id: r.calendarItemIdentifier,
                                         title: title,
                                         notes: (r.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                                         list: r.calendar?.title ?? "Reminders",
                                         due: r.dueDateComponents,
                                         priority: r.priority,
                                         repeatDays: Self.days(of: r.recurrenceRules?.first, from: r.dueDateComponents))
                })
            }
        }
    }

    /// Orbit repeats on days of the week, so only daily and weekly reminders carry over as routines.
    nonisolated private static func days(of rule: EKRecurrenceRule?, from due: DateComponents?) -> [Int] {
        guard let rule = rule, rule.interval == 1 else { return [] }
        switch rule.frequency {
        case .daily: return Array(1...7)
        case .weekly:
            let days = (rule.daysOfTheWeek ?? []).map { $0.dayOfTheWeek.rawValue }.sorted()
            if !days.isEmpty { return days }
            // Weekly without a day means the day it's due.
            return due.flatMap { Foundation.Calendar.current.date(from: $0) }.map { [Day.weekday($0)] } ?? []
        default: return []
        }
    }

    func isBroughtIn(_ reminder: PhoneReminder) -> Bool { broughtIn.contains(reminder.id) }

    /// Copies them into Orbit: into the plan with a day, onto a list of the same name without one.
    func bringIn(_ reminders: [PhoneReminder], into orbit: AppStore) {
        for reminder in reminders {
            if let task = reminder.task() {
                orbit.add(task)
            } else {
                let name = reminder.list.trimmingCharacters(in: .whitespaces)
                let list = orbit.lists.first { $0.name.lowercased() == name.lowercased() }?.id
                    ?? orbit.addList(name: name.isEmpty ? "Reminders" : name, emoji: "📋")
                orbit.addItem(reminder.item, to: list)
            }
            broughtIn.insert(reminder.id)
        }
        defaults.set(Array(broughtIn), forKey: "reminders.broughtIn")
        objectWillChange.send()
    }
}
