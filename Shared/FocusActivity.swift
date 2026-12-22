import ActivityKit
import AppIntents
import Foundation

/// The focus timer on the Lock Screen and in the Dynamic Island.
struct FocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var emoji: String
        /// 0xRRGGBB
        var color: Int
        /// The timed step that's running, and the one after it.
        var step: String?
        var next: String?
        var start: Date
        var end: Date
        /// What's left while it's paused. Nothing while it runs.
        var pausedLeft: TimeInterval?
        var finished: Bool = false
    }
}

/// The buttons on it. iOS runs these in the app, not in the widget.
@available(iOS 17.0, *)
struct FocusControlIntent: LiveActivityIntent {
    enum Action: String { case pause, resume, minute, stop }

    static let title: LocalizedStringResource = "Focus timer"
    static let isDiscoverable = false

    @Parameter(title: "Action") var action: String

    init() {}
    init(_ action: Action) { self.action = action.rawValue }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let action = Action(rawValue: action) { await FocusRemote.run?(action.rawValue) }
        return .result()
    }
}

/// Set by the app when it starts.
@MainActor
enum FocusRemote {
    static var run: ((String) async -> Void)?
}
