import SwiftUI
import UIKit

// MARK: - Buttons

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// For a button made of glass. Liquid Glass swells and lights up under the finger by itself.
struct GlassPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shrink = configuration.isPressed && !GlassSupport.isLiquid
        return configuration.label
            .scaleEffect(shrink ? 0.96 : 1)
            .opacity(shrink ? 0.88 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Full-width muted purple capsule ("Suggest for me", "Continue").
struct PrimaryButton: View {
    let title: String
    var leading: String? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 10) {
                if let leading = leading { Text(leading) }
                Text(title)
            }
            .font(.ui(16, .semibold))
            .foregroundColor(enabled ? .white : Theme.disabledText)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Capsule().fill(enabled ? Theme.button : Theme.disabledButton))
            .overlay(Capsule().stroke(enabled ? Theme.buttonBorder : Color.clear, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .animation(.easeInOut(duration: 0.25), value: enabled)
    }
}

/// Frosted capsule that sits on top of busy content.
struct GlassButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Text(title)
                .font(.ui(16, .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .contentShape(Capsule())
                .liquidGlass(in: Capsule(), tint: Theme.button.opacity(0.6))
        }
        .buttonStyle(GlassPressStyle())
    }
}

/// Small round icon button used in headers.
struct CircleIconButton: View {
    let systemName: String
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundColor(Theme.text)
                .frame(width: size, height: size)
                .contentShape(Circle())
                .liquidGlass(in: Circle())
        }
        .buttonStyle(GlassPressStyle())
    }
}

// MARK: - Chips & pills

struct ChoiceChip: View {
    let emoji: String
    let title: String
    let selected: Bool

    var body: some View {
        HStack(spacing: 7) {
            Text(emoji).font(.system(size: 15))
            Text(title)
                .font(.ui(15, .medium))
                .foregroundColor(Theme.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 13)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(selected ? Theme.chipSelected : Theme.chip))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(selected ? Theme.hint : Theme.chipBorder, lineWidth: selected ? 1.5 : 1)
        )
        .scaleEffect(selected ? 1.02 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
    }
}

/// Uppercase capsule label ("MORNING (3) ⌄").
struct Pill: View {
    let icon: String?
    let text: String
    let color: Color
    var count: Int? = nil
    var expanded: Bool? = nil
    var large: Bool = false
    /// Priority shapes (▲ ● ▼) are drawn smaller than the time-of-day symbols.
    var smallIcon: Bool = false
    var quiet: Bool = false

    var body: some View {
        HStack(spacing: large ? 7 : 6) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: smallIcon ? 9 : (large ? 12.5 : 11), weight: .medium))
            }
            Text(label)
                .font(.ui(large ? 12.5 : 12, .medium))
                .tracking(large ? 2.2 : 2)
                .lineLimit(1)
                .contentTransition(.numericText())
            if let expanded = expanded {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .rotationEffect(.degrees(expanded ? 0 : -90))
                    .padding(.leading, 7)
            }
        }
        .foregroundColor(quiet ? Theme.secondaryText : Theme.pillText)
        .padding(.leading, large ? 13 : 10)
        .padding(.trailing, large ? (expanded == nil ? 11 : 15) : 8)
        .frame(height: large ? 31 : 24)
        .background(Capsule().fill(color))
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: count)
    }

    private var label: String {
        if let count = count { return "\(text) (\(count))" }
        return text
    }
}

extension Pill {
    init(tod: TimeOfDay, count: Int? = nil, expanded: Bool? = nil, large: Bool = false) {
        self.init(icon: tod.icon, text: tod.label.uppercased(), color: tod.pillColor, count: count, expanded: expanded, large: large)
    }

    init(priority: Priority, count: Int? = nil, expanded: Bool? = nil, large: Bool = false) {
        self.init(icon: priority.symbol, text: priority.title, color: priority.pillColor, count: count, expanded: expanded, large: large, smallIcon: true)
    }

    /// Over what's finished: "DONE (4) · 1 SKIPPED".
    init(done title: String, expanded: Bool) {
        self.init(icon: "checkmark", text: title.uppercased(), color: Priority.none.pillColor, expanded: expanded, large: true, quiet: true)
    }
}

/// Dashed "add here" slot.
struct DashedSlot: View {
    let placeholder: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(placeholder)
                    .font(.ui(14.5))
                    .foregroundColor(Theme.placeholder)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.softText)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Theme.menuPill))
            }
            .padding(.leading, 14.5)
            .padding(.trailing, 14)
            .frame(height: 44)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.4, dash: [6, 4.5]))
            )
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Task bits

struct EmojiBadge: View {
    let emoji: String
    let color: Color
    var size: CGFloat = 30
    var muted: Bool = false

    var body: some View {
        Text(emoji)
            .font(.system(size: size * 0.5))
            .saturation(muted ? 0.35 : 1)
            .opacity(muted ? 0.7 : 1)
            .frame(width: size, height: size)
            .background(Circle().fill(muted ? color.muted : color))
    }
}

/// Tick circle. Pops and sends out a ring when a task is completed.
struct CheckCircle: View {
    let status: TaskStatus?
    var size: CGFloat = 20
    /// Grey, for under Done.
    var quiet: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringScale: CGFloat = 1
    @State private var ringOpacity: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.hint, lineWidth: 2)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)
            switch status {
            case .some(.done):
                ZStack {
                    Circle().fill(quiet ? Theme.skipped : Theme.ink)
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.5, weight: .heavy))
                        .foregroundColor(quiet ? .white : Theme.onInk)
                }
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            case .some(.skipped):
                ZStack {
                    Circle().fill(Theme.skipped)
                    Image(systemName: "xmark")
                        .font(.system(size: size * 0.45, weight: .heavy))
                        .foregroundColor(.white)
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            case .none:
                Circle().strokeBorder(Theme.text, lineWidth: max(1.6, size * 0.09))
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.32, dampingFraction: 0.55), value: status)
        .onChange(of: status) { newValue in
            guard newValue == .done, !reduceMotion else { return }
            ringScale = 1
            ringOpacity = 0.9
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.55)) {
                    ringScale = 2.1
                    ringOpacity = 0
                }
            }
        }
    }
}

/// A card row for a planned task. Tap the circle once to complete, twice quickly to skip.
struct TaskCard: View {
    let emoji: String
    let title: String
    let meta: String
    let color: Color
    let status: TaskStatus?
    var highlighted: Bool = false
    var upNext: Bool = false
    /// It's under Done: grey and flat, so what's left stands out.
    var quiet: Bool = false
    /// What it's worth, or what it paid.
    var points: PointsLabel? = nil
    var onTap: () -> Void = {}
    var onCheck: () -> Void
    var onSkip: () -> Void

    @State private var pulse = false

    var body: some View {
        HStack(spacing: 10) {
            EmojiBadge(emoji: emoji, color: color, size: 30, muted: status != nil)
                .saturation(quiet ? 0 : 1)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.ui(15, .semibold))
                    .strikethrough(status != nil, color: Theme.secondaryText)
                    .foregroundColor(status != nil ? Theme.secondaryText : Theme.text)
                    .lineLimit(2)
                if status == nil && !meta.isEmpty {
                    Text(meta)
                        .font(.ui(12))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 6)
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                points
                checkArea
            }
        }
        .padding(.leading, 11.5)
        .padding(.trailing, 2)
        .padding(.vertical, 1.5)
        .frame(minHeight: 47)
        .background(QuietCard(quiet: quiet))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(upNext && status == nil ? Theme.accent.opacity(0.7) : Theme.cardBorder, lineWidth: upNext && status == nil ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture { onTap() }
        .animation(.easeInOut(duration: 0.25), value: status)
    }

    private var checkArea: some View {
        ZStack {
            if highlighted {
                Circle()
                    .fill(Theme.chipSelected)
                    .frame(width: 38, height: 38)
                    .scaleEffect(pulse ? 1.12 : 0.94)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = true }
            }
            CheckCircle(status: status, quiet: quiet)
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .gesture(
            TapGesture(count: 2).onEnded { onSkip() }
                .exclusively(before: TapGesture(count: 1).onEnded { onCheck() })
        )
    }
}

/// What a row stands on: a card, or nothing but its outline once it's under Done.
struct QuietCard: View {
    let quiet: Bool
    var radius: CGFloat = 16

    var body: some View {
        if !quiet {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2)
        }
    }
}

// MARK: - Routine card

/// Repeating tasks folded into one card: how far along they are, what's next, and the emoji still to do.
struct RoutineCard: View {
    let tod: TimeOfDay
    let progress: Routines.Progress
    let left: [PlanTask]
    let open: Bool
    var upNext: Bool = false
    /// The finished part of a routine, under Done.
    var quiet: Bool = false
    var line: String? = nil
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 11) {
                ring.saturation(quiet ? 0 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Routines.title(tod))
                        .font(.ui(15.5, .semibold))
                        .foregroundColor(progress.finished || quiet ? Theme.secondaryText : Theme.text)
                    Text(line ?? progress.line)
                        .font(.ui(12.5))
                        .foregroundColor(Theme.secondaryText)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if !open && !left.isEmpty { emojis }
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.secondaryText)
                    .rotationEffect(.degrees(open ? 0 : -90))
            }
            .padding(.leading, 10)
            .padding(.trailing, 15)
            .frame(minHeight: 58)
            .background(QuietCard(quiet: quiet, radius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(upNext && !progress.finished ? Theme.accent.opacity(0.7) : Theme.cardBorder, lineWidth: upNext && !progress.finished ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(Routines.title(tod)), \(line ?? progress.line)")
        .accessibilityHint(open ? "Folds the routine away" : "Shows its tasks")
    }

    private var ring: some View {
        let fraction = Double(progress.done + progress.skipped) / Double(max(1, progress.total))
        return ZStack {
            Circle().fill(tod == .evening ? Color(dark: 0x37346A, light: 0xD9CEFF) : (tod == .morning ? Color(dark: 0x6D6747, light: 0xFBDCCF) : tod.pillColor)).frame(width: 29, height: 29)
            Image(systemName: progress.finished || quiet ? "checkmark" : tod.icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Theme.pillText)
            Circle().stroke(Theme.track, lineWidth: 2.5).frame(width: 36, height: 36)
            Circle()
                .trim(from: 0, to: CGFloat(fraction))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 36, height: 36)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: fraction)
        }
        .frame(width: 38, height: 38)
    }

    private var emojis: some View {
        HStack(spacing: -7) {
            ForEach(left.prefix(3)) { task in
                EmojiBadge(emoji: task.emoji, color: Color.task(task.color), size: 23, muted: false)
                    .overlay(Circle().stroke(Theme.card, lineWidth: 2))
            }
            if left.count > 3 {
                Text("+\(left.count - 3)")
                    .font(.ui(11.5, .semibold))
                    .foregroundColor(Theme.secondaryText)
                    .padding(.leading, 12)
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// The tasks of an open routine, set in from its card.
struct RoutineList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 10) { content }
            .padding(.leading, 16)
            .overlay(alignment: .leading) {
                Capsule().fill(Theme.menuPill).frame(width: 2).padding(.leading, 4)
            }
            .transition(.opacity.combined(with: .offset(y: -8)))
    }
}

// MARK: - Header bits

/// Streak flame and completed-task orb with their counts. Both idle-animate.
struct StreakBadges: View {
    let streak: Int
    let gems: Int

    var body: some View {
        HStack(spacing: 13) {
            HStack(spacing: 7) {
                LivingFlame(height: 21, aspect: 0.72, style: .soft, embers: true)
                Text("\(streak)")
                    .font(.ui(14, .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            HStack(spacing: 9) {
                LivingOrb(size: 17, tone: .silver, twinkles: true)
                Text("\(gems)")
                    .font(.ui(14, .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .foregroundColor(Theme.text)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: streak)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: gems)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) day streak, \(gems) tasks completed")
    }
}

/// "••• | +" capsule.
struct MenuPlusCapsule<MenuContent: View>: View {
    @ViewBuilder var menu: () -> MenuContent
    var onPlus: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                menu()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 49, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More")
            Button {
                Haptics.light()
                onPlus()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 49, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Add")
        }
        .foregroundColor(Theme.text)
        .liquidGlass(in: Capsule())
    }
}

/// Round glass button for a header ("new list").
struct GlassCircleButton: View {
    let systemName: String
    var size: CGFloat = 44
    var iconSize: CGFloat = 18
    /// Colors the symbol's badge layer (the "+" on "rectangle.stack.badge.plus").
    var badge: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .medium))
                .symbolRenderingMode(badge == nil ? SymbolRenderingMode.monochrome : SymbolRenderingMode.palette)
                .foregroundStyle(Theme.text, badge ?? Theme.text)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .liquidGlass(in: Circle())
    }
}

/// Small cloud next to the streak badges showing sync state.
struct SyncBadge: View {
    let state: SyncEngine.State

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(color)
            .frame(width: 30, height: 30)
            .liquidGlass(in: Circle(), interactive: false)
            .accessibilityLabel(label)
    }

    private var symbol: String {
        switch state {
        case .off: return "icloud"
        case .idle: return "checkmark.icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .failed: return "exclamationmark.icloud"
        }
    }

    private var color: Color {
        switch state {
        case .failed: return Theme.danger
        case .syncing: return Theme.hint
        default: return Theme.secondaryText
        }
    }

    private var label: String {
        switch state {
        case .failed: return "Sync problem"
        case .syncing: return "Syncing"
        default: return "Synced"
        }
    }
}

/// Before iOS 26: fades scrolled content out under the status bar and a pinned header.
/// On iOS 26 the scroll views' soft edge effect does this, so nothing is drawn.
struct TopFade: View {
    var color: Color = Theme.background
    /// Height of a pinned header below the status bar, if any.
    var header: CGFloat = 0

    @State private var topInset: CGFloat = 47

    var body: some View {
        if !GlassSupport.isLiquid {
            fade
        }
    }

    private var fade: some View {
        let reach = header > 0 ? header + 16 : 14
        let total = topInset + reach
        return VStack(spacing: 0) {
            LinearGradient(stops: [
                Gradient.Stop(color: color, location: 0),
                Gradient.Stop(color: color, location: header > 0 ? (topInset + header * 0.35) / total : 0.62),
                Gradient.Stop(color: color.opacity(0), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: total)
            Spacer(minLength: 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            // Read the status bar height once, after layout (reading it during layout can loop).
            DispatchQueue.main.async {
                let windows = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap { $0.windows }
                let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
                if let top = window?.safeAreaInsets.top, top > 0, top != topInset { topInset = top }
            }
        }
    }
}

struct SheetHandle: View {
    var body: some View {
        Capsule()
            .fill(Theme.text.opacity(0.25))
            .frame(width: 36, height: 5)
            .padding(.top, 8)
    }
}

/// Section title used inside sheets.
struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.ui(12, .semibold))
            .tracking(1.5)
            .foregroundColor(Theme.secondaryText)
    }
}

struct SelectCapsule: View {
    let title: String
    let selected: Bool
    var color: Color = Theme.chipSelected

    var body: some View {
        Text(title)
            .font(.ui(14, .semibold))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 13)
            .frame(height: 32)
            .background(Capsule().fill(selected ? color : Theme.chip))
            .overlay(Capsule().stroke(selected ? Theme.hint : Theme.chipBorder, lineWidth: selected ? 1.5 : 1))
            .animation(.easeInOut(duration: 0.2), value: selected)
    }
}
