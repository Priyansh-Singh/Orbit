import SwiftUI

// The small pieces around the planet: cards, rings, moons, the days of the week, and how a day or a goal is put into words.

enum GoalText {
    /// "May 25", with the year only when it isn't this one.
    static func day(_ key: String) -> String {
        guard let date = Day.date(fromKey: key) else { return key }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year) ? "MMMd" : "yMMMd")
        return f.string(from: date)
    }

    static func number(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
    }

    static func goodDays(_ value: Double) -> String {
        let n = (value * 10).rounded() / 10
        return "\(number(n)) good day\(n == 1 ? "" : "s")"
    }

    static func count(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }

    /// The right end of a goal's row.
    static func when(_ goal: GameGoal) -> String {
        if goal.isDone { return goal.ended.map { "done \(day($0))" } ?? "done" }
        if goal.isAsleep { return "asleep" }
        if goal.measure != "finish" { return "\(goal.count ?? 0) of \(goal.target ?? 0)" }
        return goal.due.map { "by \(day($0))" } ?? "\(Int(goal.progress))%"
    }

    static func who(_ by: String) -> String {
        ["claude": "Claude", "you": "You", "gemini": "Gemini", "app": "Orbit"][by] ?? "Claude"
    }

    /// Who says what a task is worth.
    static func source(of price: GameView.Price) -> String {
        ["claude": "Claude's price", "you": "Your price", "list": "From the price list", "gemini": "A rough price from Gemini", "guess": "A rough guess"][price.by] ?? ""
    }

    static func line(for today: GameView.Today) -> String {
        let score = today.score
        if score.big { return "A big day. It counts as a good day and a half." }
        if score.isGood { return "That's a good day ✨" }
        if score.points > 0 { return "\(score.bar - score.points) more for a good day" }
        return score.resting ? "You're on a break. Nothing is expected." : "\(score.bar) points make a good day"
    }
}

/// A card on the Planet tab.
struct Panel<Content: View>: View {
    var tinted = false
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(tinted ? Theme.chipSelected : Theme.card)
                    .shadow(color: Theme.lift, radius: 9, x: 0, y: 3)
            )
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(tinted ? Color.clear : Theme.cardBorder, lineWidth: 1))
    }
}

struct PanelHead: View {
    let title: String
    var value: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(AppFont.display(21))
                .foregroundColor(Theme.text)
                .lineLimit(2)
            Spacer(minLength: 4)
            Text(value)
                .font(.ui(14))
                .foregroundColor(Theme.secondaryText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Plain text on a card.
struct PanelText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.ui(14.5))
            .foregroundColor(Theme.softText)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// "Add a step", "That's not right": a quiet button in the accent colour.
struct LinkButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon = icon { Image(systemName: icon).font(.system(size: 12, weight: .bold)) }
                Text(title).font(.ui(15, .medium))
            }
            .foregroundColor(Theme.hint)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A button on a card.
struct PanelButton: View {
    let title: String
    var strong = false
    var enabled = true
    var wide = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Text(title)
                .font(.ui(15, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundColor(enabled ? (strong ? Theme.onInverse : Theme.text) : Theme.tertiaryText)
                .padding(.horizontal, 16)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: 44)
                .background(Capsule().fill(strong ? Theme.inverse : Theme.menuPill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
    }
}

struct GoalRing<Center: View>: View {
    let fraction: Double
    let size: CGFloat
    var width: CGFloat = 5
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(Theme.track, lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, fraction))))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(fraction > 0 ? 1 : 0)
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: fraction)
            center()
        }
        .padding(width / 2)
        .frame(width: size, height: size)
    }
}

extension GoalRing where Center == EmptyView {
    init(fraction: Double, size: CGFloat, width: CGFloat = 5) {
        self.init(fraction: fraction, size: size, width: width) { EmptyView() }
    }
}

struct GoalBar: View {
    let fraction: Double
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: max(fraction > 0 ? height : 0, geo.size.width * CGFloat(max(0, min(1, fraction)))))
                    .animation(.spring(response: 0.6, dampingFraction: 0.85), value: fraction)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The part of a moon that's lit: nothing, a crescent, half, full.
struct MoonShape: Shape {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2, c = CGPoint(x: rect.midX, y: rect.midY)
        let bend = CGFloat(1 - 2 * max(0, min(1, progress))) * r, k: CGFloat = 0.5523
        var path = Path()
        path.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        path.addCurve(to: CGPoint(x: c.x + bend, y: c.y), control1: CGPoint(x: c.x + bend * k, y: c.y + r), control2: CGPoint(x: c.x + bend, y: c.y + r * k))
        path.addCurve(to: CGPoint(x: c.x, y: c.y - r), control1: CGPoint(x: c.x + bend, y: c.y - r * k), control2: CGPoint(x: c.x + bend * k, y: c.y - r))
        path.closeSubpath()
        return path
    }
}

struct MoonIcon: View {
    let progress: Double
    var size: CGFloat = 30
    var asleep = false

    /// Where its craters are and how big, for a moon of size 1.
    fileprivate static let craters: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(0.34, 0.31, 0.1), (0.62, 0.22, 0.05), (0.7, 0.5, 0.125), (0.43, 0.6, 0.065), (0.55, 0.81, 0.08), (0.21, 0.55, 0.045)]

    var body: some View {
        ZStack {
            Circle().fill(Color(dark: 0x2A2A2E, light: 0xE8E3F2))
            MoonShape(progress: progress / 100).fill(Color(dark: 0xF0D9A8, light: 0xF3CF8F))
            // Up close there's more to see.
            if size > 60 { surface.clipShape(MoonShape(progress: progress / 100)) }
            Circle().stroke(Theme.text.opacity(size > 60 ? 0.06 : 0.14), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .saturation(asleep ? 0.2 : 1)
        .opacity(asleep ? 0.7 : 1)
        .animation(.easeInOut(duration: 0.6), value: progress)
        .accessibilityHidden(true)
    }
}

extension MoonIcon {
    private var surface: some View {
        ZStack {
            ForEach(MoonIcon.craters.indices, id: \.self) { i in
                let crater = MoonIcon.craters[i]
                Circle()
                    .fill(Color(dark: 0xC9A768, light: 0xDDA95B).opacity(0.42))
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: size / 90).offset(y: size / 110).clipShape(Circle()))
                    .frame(width: crater.r * 2 * size, height: crater.r * 2 * size)
                    .position(x: crater.x * size, y: crater.y * size)
            }
            RadialGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0)], center: UnitPoint(x: 0.68, y: 0.26), startRadius: 0, endRadius: size * 0.55)
            RadialGradient(colors: [Color.clear, Color(dark: 0x9A6E3C, light: 0xC98A48).opacity(0.38)], center: UnitPoint(x: 0.62, y: 0.34), startRadius: size * 0.38, endRadius: size * 0.78)
        }
        .frame(width: size, height: size)
    }
}

/// The eight stages of a planet, as dots on a line.
struct StageTrack: View {
    let planet: GamePlanet

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<planet.stages.count, id: \.self) { i in
                if i > 0 {
                    Capsule()
                        .fill(i < planet.stage ? Theme.accent : Theme.track)
                        .frame(maxWidth: .infinity)
                        .frame(height: 3)
                }
                dot(i + 1)
            }
        }
        .frame(height: 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage \(planet.stage) of \(planet.stages.count), \(planet.stages[max(0, planet.stage - 1)])")
    }

    @ViewBuilder private func dot(_ stage: Int) -> some View {
        if stage == planet.stage {
            Circle()
                .fill(Theme.accent)
                .frame(width: 16, height: 16)
                .padding(4)
                .background(Circle().fill(Theme.chipSelected))
        } else {
            Circle()
                .fill(stage < planet.stage ? Theme.accent : Theme.track)
                .frame(width: 10, height: 10)
        }
    }
}

/// The last seven days: how high each one came, and its bar as a short line.
struct WeekBars: View {
    let days: [GameView.Score]
    let today: String

    var body: some View {
        let most = max(1, days.map { max($0.points, $0.bar) }.max() ?? 1)
        HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(day.isGood ? Theme.accent : Theme.track)
                            .frame(width: 12, height: max(4, CGFloat(day.points) / CGFloat(most) * 42))
                        Capsule()
                            .fill(Theme.tertiaryText.opacity(0.55))
                            .frame(width: 22, height: 2)
                            .padding(.bottom, CGFloat(day.bar) / CGFloat(most) * 42)
                            .opacity(day.resting ? 0 : 1)
                    }
                    .frame(height: 46, alignment: .bottom)
                    Text(Day.weekdayLetter(Day.date(fromKey: day.day) ?? Date()))
                        .font(.ui(11, .semibold))
                        .foregroundColor(day.day == today ? Theme.text : Theme.tertiaryText)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Day.weekdayName(Day.date(fromKey: day.day) ?? Date())), \(day.points) of \(day.bar) points")
            }
        }
    }
}

/// What a task is worth, at the end of its row: 5, ~5 while it's only a guess, +5 once it's done.
struct PointsLabel: View {
    enum Kind { case worth, rough, paid, big }
    let text: String
    let kind: Kind
    var quiet = false

    var body: some View {
        if kind == .big {
            Text(text)
                .font(.ui(11.5, .semibold))
                .foregroundColor(Theme.pillText)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(Theme.chipSelected))
                .fixedSize()
                .accessibilityLabel("A big day")
        } else {
            Text(text)
                .font(.ui(13, .medium))
                .monospacedDigit()
                .foregroundColor(kind == .paid && !quiet ? Theme.hint : (kind == .rough ? Theme.tertiaryText : Theme.secondaryText))
                .fixedSize()
                .accessibilityLabel(kind == .paid ? "\(text) points" : "worth \(text) points")
        }
    }

    /// For something that isn't a task yet.
    init(_ price: GameView.Price) {
        text = price.big ? "Big day" : price.rough ? "~\(price.p)" : "\(price.p)"
        kind = price.big ? .big : price.rough ? .rough : .worth
    }

    /// Nothing for something the rules haven't looked at yet.
    init?(_ id: UUID, day: String?, in game: GameView?, quiet: Bool = false) {
        guard let game = game else { return nil }
        self.quiet = quiet
        if let day = day, let paid = game.paid(for: id, on: day), paid.part == nil {
            text = "+\(paid.p)"
            kind = .paid
        } else if let price = game.price(of: id) {
            text = price.big ? "Big day" : price.rough ? "~\(price.p)" : "\(price.p)"
            kind = price.big ? .big : price.rough ? .rough : .worth
        } else {
            return nil
        }
    }
}
