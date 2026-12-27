import SwiftUI
import UIKit

/// Asking Claude, the game master, with your own Claude plan. Orbit can't talk to Claude by itself, so it opens a new chat
/// with the question already typed. Claude answers through the sync repository (the planner skill).
enum ClaudeLink {
    static let prices = "Use my Orbit planner skill: price my new Orbit tasks."
    static let checkIn = "Use my Orbit planner skill: do my Orbit check-in now."

    /// Sends what's new to GitHub first, so it's there when Claude looks. `done` says what happened, for a line on the screen.
    @MainActor
    static func ask(_ question: String, cloud: SyncEngine, done: @escaping (String) -> Void) {
        guard cloud.isOn else {
            done("Turn on GitHub sync in Settings first, so Claude can see your tasks")
            return
        }
        cloud.flush()
        var parts = URLComponents(string: "https://claude.ai/new")
        parts?.queryItems = [URLQueryItem(name: "q", value: question)]
        guard let url = parts?.url else { return }
        // If the app opens without the question in it, it only has to be pasted.
        UIPasteboard.general.string = question
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { inApp in
            if inApp {
                done("Press send in Claude. If it's empty, paste: the question is copied.")
            } else {
                UIApplication.shared.open(url)
                done("Press send in Claude. The points show up here by themselves.")
            }
        }
    }
}

/// A rough price for tasks that aren't on Claude's list, from Gemini when that's allowed, so nobody has to wait to start.
/// Claude looks at them later: when asked, or at 11 PM (docs/game.md).
@MainActor
final class RoughPricing {
    static let shared = RoughPricing()
    private var asked = Set<String>()
    private var waiting: Task<Void, Never>?
    private var rest = Date.distantPast

    /// Looks a moment after something changed, so one round can price several new tasks.
    func look(_ store: AppStore) {
        guard Gemini.shared.isOn, store.settings.geminiPoints == "yes", !Demo.isActive, waiting == nil, Date() > rest else { return }
        waiting = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await self.price(store)
            self.waiting = nil
        }
    }

    private func price(_ store: AppStore) async {
        guard let client = Gemini.shared.client, let game = store.game else { return }
        var todo: [(id: UUID, title: String, minutes: Int)] = []
        for text in game.unpriced where game.prices[text]?.by == "guess" {
            guard let id = UUID(uuidString: text), let thing = store.titleAndMinutes(of: id), !asked.contains(text + thing.title) else { continue }
            todo.append((id: id, title: thing.title, minutes: thing.minutes))
            if todo.count == 12 { break }
        }
        guard !todo.isEmpty else { return }
        for task in todo { asked.insert(task.id.uuidString + task.title) }
        do {
            let found = try await client.prices(for: todo.map { (title: $0.title, minutes: $0.minutes) }, guide: store.data.game["guide/prices"]?.text ?? "")
            for price in found {
                store.play(.price(id: todo[price.index].id, points: price.points, why: price.why, big: price.whole, by: "gemini"))
            }
        } catch {
            // The guess stays, and Claude sorts it out later. The free requests are for planning, so don't keep trying.
            rest = Date().addingTimeInterval(600)
        }
    }
}

extension AppStore {
    /// A task on a day or an item on a list, by its id.
    func titleAndMinutes(of id: UUID) -> (title: String, minutes: Int)? {
        if let task = task(withId: id) { return (title: task.title, minutes: task.minutes) }
        for list in lists {
            if let item = list.items.first(where: { $0.id == id }) { return (title: item.title, minutes: item.minutes ?? 15) }
        }
        return nil
    }
}
