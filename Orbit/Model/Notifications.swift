import Foundation
import UIKit
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    func configure() {
        center.delegate = self
    }

    // Show banners even while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func requestPermission(_ done: @escaping (Bool) -> Void) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    func status(_ done: @escaping (UNAuthorizationStatus) -> Void) {
        center.getNotificationSettings { settings in
            DispatchQueue.main.async { done(settings.authorizationStatus) }
        }
    }

    /// Rebuilds reminders for the next 7 days (iOS allows 64 pending; we keep under 60).
    func reschedule(_ data: AppData, completion: (() -> Void)? = nil) {
        let center = self.center
        center.getPendingNotificationRequests { pending in
            let old = pending.map { $0.identifier }.filter { $0.hasPrefix("task.") }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard data.settings.notifications else {
                completion?()
                return
            }

            let cal = Calendar.current
            let now = Date()
            let today = cal.startOfDay(for: now)
            let lead = data.settings.leadMinutes
            var requests: [UNNotificationRequest] = []

            dayLoop: for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
                let key = Day.key(day)
                let weekday = cal.component(.weekday, from: day)
                let todays = data.tasks
                    .filter { $0.startMinute != nil && $0.occurs(onKey: key, weekday: weekday) }
                    .sorted(by: PlanTask.ordering)
                for task in todays {
                    if data.status[key]?[task.id.uuidString] != nil { continue }
                    // A task that starts its own timer says so when it's due. Tapping that opens Orbit with the timer going.
                    if task.autoStart == true, lead > 0, let due = cal.date(byAdding: .minute, value: task.startMinute ?? 0, to: day), due > now {
                        let content = UNMutableNotificationContent()
                        content.title = "\(task.emoji) \(task.title)"
                        content.body = "Your timer is ready. Tap to start it."
                        content.sound = .default
                        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: due)
                        requests.append(UNNotificationRequest(identifier: "task.\(task.id.uuidString).\(key).start", content: content,
                                                              trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                    }
                    let fireMinute = (task.startMinute ?? 0) - lead
                    guard let fire = cal.date(byAdding: .minute, value: fireMinute, to: day), fire > now else { continue }

                    let content = UNMutableNotificationContent()
                    content.title = "\(task.emoji) \(task.title)"
                    content.body = lead > 0 ? "Starts in \(lead) mins" : "Starting now. You've got this."
                    content.sound = .default
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    requests.append(UNNotificationRequest(identifier: "task.\(task.id.uuidString).\(key)", content: content, trigger: trigger))
                    if requests.count >= 58 { break dayLoop }
                }
            }
            let group = DispatchGroup()
            for request in requests {
                group.enter()
                center.add(request) { _ in group.leave() }
            }
            group.notify(queue: .main) { completion?() }
        }
    }

    /// Says when the time is up. With timed steps it announces each next one too, also while Orbit is closed.
    func scheduleFocusEnd(at date: Date, title: String, steps: [Subtask] = []) {
        cancelFocusEnd()
        var at = date
        for (i, step) in steps.enumerated().dropFirst().prefix(FocusNotice.maxSteps) {
            let next = UNMutableNotificationContent()
            next.title = "Next: \(step.title)"
            next.body = "\(step.minutes ?? 1) min · \(steps[i - 1].title) is done"
            next.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, at.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: FocusNotice.step(i), content: next, trigger: trigger), withCompletionHandler: nil)
            at = at.addingTimeInterval(TimeInterval(min(60, step.minutes ?? 1) * 60))
        }
        let content = UNMutableNotificationContent()
        content.title = "Focus session done ✨"
        content.body = title.isEmpty ? "Nice work. Take a breath and stretch." : "Nice work on \(title). Take a breath."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, at.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: "focus.end", content: content, trigger: trigger), withCompletionHandler: nil)
    }

    func cancelFocusEnd() {
        center.removePendingNotificationRequests(withIdentifiers: ["focus.end"] + (1...FocusNotice.maxSteps).map(FocusNotice.step))
    }

    private enum FocusNotice {
        static let maxSteps = 12
        static func step(_ i: Int) -> String { "focus.step.\(i)" }
    }
}

enum Haptics {
    static var enabled = true

    static func light() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func medium() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
