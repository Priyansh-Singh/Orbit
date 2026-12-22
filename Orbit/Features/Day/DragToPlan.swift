import SwiftUI
import UniformTypeIdentifiers

/// What's being dragged, and the gap it would land in. Hold a task and move it to pick it up.
final class PlanDrag: ObservableObject {
    /// The line that shows where the task would go.
    struct Gap: Equatable {
        /// The row the line is drawn at, or a section's "add here" slot.
        var anchor: String
        var below: Bool
        var spot: Arrange.Spot
        /// Shown on the line when the task would get another time.
        var time: String?
    }

    var task: PlanTask?
    /// The day it was picked up on, when that isn't the one on screen.
    var day: Date?
    @Published var gap: Gap?
    @Published var overDay: String?
}

/// Drops onto one row (above or below its middle), a section's title or its empty slot.
struct PlanGapDrop: DropDelegate {
    let drag: PlanDrag
    let anchor: String
    let section: TimeOfDay
    /// The section's tasks above and below the gap, for a drop in the upper or the lower half.
    let gap: (_ lower: Bool) -> (before: [PlanTask], after: [PlanTask])
    let height: CGFloat
    let grouping: Bool
    let onDrop: (PlanTask, Arrange.Spot) -> Void

    func validateDrop(info: DropInfo) -> Bool { drag.task != nil }

    func dropEntered(info: DropInfo) { aim(info) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        aim(info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if drag.gap?.anchor == anchor { drag.gap = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        aim(info)
        guard let task = drag.task, let spot = drag.gap?.spot else { return false }
        drag.task = nil
        drag.gap = nil
        onDrop(task, spot)
        return true
    }

    private func aim(_ info: DropInfo) {
        guard let task = drag.task else { return }
        let lower = info.location.y > height / 2
        let around = gap(lower)
        let spot = Arrange.spot(for: task, in: section, before: around.before, after: around.after, grouping: grouping)
        let time = spot.startMinute == task.startMinute ? nil : spot.startMinute.map { Day.timeString($0) }
        let next = PlanDrag.Gap(anchor: anchor, below: lower, spot: spot, time: time)
        if drag.gap != next {
            if drag.gap?.anchor != anchor || drag.gap?.below != lower { Haptics.selection() }
            drag.gap = next
        }
    }
}

/// Drops onto a day of the week strip.
struct PlanDayDrop: DropDelegate {
    let drag: PlanDrag
    let day: Date
    let onDrop: (PlanTask, Date) -> Void

    func validateDrop(info: DropInfo) -> Bool { drag.task != nil }
    func dropEntered(info: DropInfo) {
        Haptics.selection()
        drag.overDay = Day.key(day)
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func dropExited(info: DropInfo) {
        if drag.overDay == Day.key(day) { drag.overDay = nil }
    }
    func performDrop(info: DropInfo) -> Bool {
        drag.overDay = nil
        guard let task = drag.task else { return false }
        drag.task = nil
        onDrop(task, day)
        return true
    }
}

/// The line between two tasks while one is being dragged there.
struct GapLine: View {
    let time: String?

    var body: some View {
        Capsule()
            .fill(Theme.hint)
            .frame(height: 3)
            .overlay(alignment: .leading) {
                if let time = time {
                    Text(time)
                        .font(.ui(11.5, .semibold))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.chipSelected))
                        .overlay(Capsule().stroke(Theme.hint, lineWidth: 1))
                        .offset(x: 10)
                }
            }
            .allowsHitTesting(false)
    }
}

extension View {
    /// Shows the gap line above or below this row while something hangs over it.
    func gapLine(_ gap: PlanDrag.Gap?, anchor: String) -> some View {
        overlay(alignment: .top) {
            if let gap = gap, gap.anchor == anchor, !gap.below { GapLine(time: gap.time).offset(y: -6.5) }
        }
        .overlay(alignment: .bottom) {
            if let gap = gap, gap.anchor == anchor, gap.below { GapLine(time: gap.time).offset(y: 6.5) }
        }
    }
}

/// Measures a row, so a drop knows which half it's in.
struct MeasuredHeight: ViewModifier {
    @Binding var height: CGFloat

    func body(content: Content) -> some View {
        content.background(GeometryReader { geo in
            Color.clear
                .onAppear { height = geo.size.height }
                .onChange(of: geo.size.height) { height = $0 }
        })
    }
}
