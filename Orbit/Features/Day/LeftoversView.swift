import SwiftUI

/// "3 things left from earlier": stays at the top of today until each one has somewhere to go, or until you say not now.
struct LeftoversCard: View {
    let items: [Leftovers.Item]
    var onReview: () -> Void
    var onLater: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                HStack(spacing: -8) {
                    ForEach(items.prefix(3)) { item in
                        EmojiBadge(emoji: item.task.emoji, color: Color.task(item.task.color), size: 32)
                            .overlay(Circle().stroke(Theme.leftover, lineWidth: 2))
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(LeftoversSheet.things(items.count)) left from earlier")
                        .font(.ui(16, .semibold))
                        .foregroundColor(Theme.text)
                    Text("No rush. Pick what still matters.")
                        .font(.ui(13))
                        .foregroundColor(Theme.softText)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                button("Not now", filled: false, action: onLater)
                button("Sort them out", filled: true, action: onReview)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.leftover))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.buttonBorder, lineWidth: 1))
    }

    private func button(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(title)
                .font(.ui(14.5, .semibold))
                .foregroundColor(filled ? Theme.onInverse : Theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Capsule().fill(filled ? Theme.inverse : Theme.menuPill))
        }
        .buttonStyle(PressableStyle())
    }
}

/// Goes through them one by one: today, tomorrow, another day, already done, or let it go.
struct LeftoversSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var moving: Leftovers.Item?
    var onCelebrate: () -> Void = {}

    static func things(_ n: Int) -> String { n == 1 ? "1 thing" : "\(n) things" }

    var body: some View {
        let items = store.leftovers, why = Leftovers.askWhy(items, game: store.data.game)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(items.isEmpty ? "All sorted ✨" : "Left from earlier")
                    .font(AppFont.display(27))
                    .foregroundColor(Theme.text)
                Spacer()
                Button {
                    Haptics.light()
                    dismiss()
                } label: {
                    Text(items.isEmpty ? "Done" : "Later")
                        .font(.ui(15.5, .medium))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 17)
                        .frame(height: 40)
                        .contentShape(Capsule())
                        .liquidGlass(in: Capsule())
                }
                .buttonStyle(GlassPressStyle())
            }
            .padding(.top, 24)
            Text(items.isEmpty ? "Nothing is waiting from earlier days." : "Things move. Bring along what still matters, and let the rest go.")
                .font(.ui(15))
                .foregroundColor(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 11) {
                    ForEach(items) { item in
                        row(item, ask: item.id == why?.id)
                            .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.94).combined(with: .opacity)))
                    }
                }
                .padding(.vertical, 18)
            }
            if items.count > 1 {
                HStack(spacing: 10) {
                    bulk("Let them all go", filled: false) { items.forEach { store.toggleSkip($0.task, on: day(of: $0)) } }
                    bulk("All to today", filled: true) {
                        store.carryOver(items, to: Date())
                        dismiss()
                    }
                }
                .padding(.bottom, 18)
            }
        }
        .padding(.horizontal, 20)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: items.count)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(GlassSupport.isLiquid ? nil : 36)
        .sheet(item: $moving) { item in
            RescheduleSheet(date: day(of: item), repeating: false) { target in
                Haptics.success()
                store.carryOver([item], to: target)
                moving = nil
            }
        }
    }

    private func day(of item: Leftovers.Item) -> Date { Day.date(fromKey: item.key) ?? Date() }

    private func row(_ item: Leftovers.Item, ask: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                EmojiBadge(emoji: item.task.emoji, color: Color.task(item.task.color), size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.task.title)
                        .font(.ui(16, .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(2)
                    Text("\(Day.shortTitle(day(of: item))) · \(Day.duration(item.task.minutes))")
                        .font(.ui(13))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                choice("Today", filled: true) { store.carryOver([item], to: Date()) }
                choice("Tomorrow", filled: false) { store.carryOver([item], to: Day.add(1, to: Date())) }
                icon("calendar", "Another day for \(item.task.title)") { moving = item }
                icon("checkmark", "\(item.task.title) is already done") {
                    if store.toggleDone(item.task, on: day(of: item)) { onCelebrate() }
                }
                icon("xmark", "Let \(item.task.title) go") { store.toggleSkip(item.task, on: day(of: item)) }
            }
            if ask { reasons(item).transition(.opacity) }
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.menuCard))
    }

    /// The real reason helps Claude more than the missed task does. It's asked about one thing a day at most.
    private func reasons(_ item: Leftovers.Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What got in the way?")
                .font(.ui(13.5))
                .foregroundColor(Theme.secondaryText)
            FlowLayout(spacing: 7, lineSpacing: 7) {
                ForEach(Leftovers.inTheWay, id: \.self) { why in
                    Button {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.25)) { store.play(.block(day: item.key, id: item.task.id, why: why.lowercased())) }
                    } label: { SelectCapsule(title: why, selected: false) }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .padding(.top, 2)
    }

    private func choice(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.success()
            action()
        } label: {
            Text(title)
                .font(.ui(14, .semibold))
                .foregroundColor(filled ? .white : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Capsule().fill(filled ? Theme.button : Theme.menuPill))
                .overlay(Capsule().stroke(filled ? Theme.buttonBorder : Color.clear, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.text)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.menuPill))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private func bulk(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.success()
            action()
        } label: {
            Text(title)
                .font(.ui(15.5, .semibold))
                .foregroundColor(filled ? Theme.onInverse : Theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Capsule().fill(filled ? Theme.inverse : Theme.menuPill))
        }
        .buttonStyle(PressableStyle())
    }
}
