import SwiftUI

/// What happens between ticking something and finding it under Done. It stays where it is for a moment, so you see the tick
/// and the list doesn't move under your finger while you tick the next one. Then everything ticked since moves down together.
/// The Windows app does the same (settle.ts).
@MainActor
final class Settling: ObservableObject {
    private var scope: String?
    private var seen: Set<String> = []
    private var held: Set<String> = []
    private var timer: Task<Void, Never>?

    /// `ids` is everything that's ticked in the list called `scope`. Gives back the ones that haven't moved yet.
    func waiting(in scope: String, _ ids: Set<String>) -> Set<String> {
        guard scope == self.scope else {
            self.scope = scope
            seen = ids
            held = []
            timer?.cancel()
            return []
        }
        let fresh = ids.subtracting(seen)
        seen = ids
        // Unticked again before it moved.
        held.formIntersection(ids)
        if !fresh.isEmpty {
            held.formUnion(fresh)
            timer?.cancel()
            timer = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                guard !Task.isCancelled else { return }
                self?.move()
            }
        }
        return held
    }

    private func move() {
        withAnimation(Settling.motion) {
            objectWillChange.send()
            held = []
        }
    }

    static let motion = Animation.spring(response: 0.45, dampingFraction: 0.86)
    /// A row that leaves its place sinks a little, and one that comes to Done drops in from above.
    static let leaving = AnyTransition.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity),
                                                  removal: .opacity.combined(with: .offset(y: 18)))
    static let arriving = AnyTransition.asymmetric(insertion: .opacity.combined(with: .offset(y: -16)), removal: .opacity)
}
