import SwiftUI
import UIKit

// MARK: - Liquid Glass

extension View {
    /// Liquid Glass on iOS 26 and later; a frosted look on older versions.
    @ViewBuilder
    func liquidGlass<S: Shape>(in shape: S, interactive: Bool = true, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            if Demo.off("glass") {
                self.modifier(FrostedGlassEffect(shape: shape, tint: tint))
            } else {
                self.modifier(LiquidGlassEffect(shape: shape, interactive: interactive, tint: tint))
            }
        } else {
            self.modifier(FrostedGlassEffect(shape: shape, tint: tint))
        }
    }

    /// Keeps a header pinned above scrolling content. On iOS 26 the content blurs softly as it slides under it.
    @ViewBuilder
    func pinnedHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        if #available(iOS 26.0, *) {
            if Demo.off("bar") {
                self.safeAreaInset(edge: .top, spacing: 0) { header() }
            } else {
                self.safeAreaBar(edge: .top, spacing: 0) { header() }
                    .scrollEdgeEffectStyle(.soft, for: .top)
            }
        } else {
            self.safeAreaInset(edge: .top, spacing: 0) { header() }
        }
    }
}

@available(iOS 26.0, *)
private struct LiquidGlassEffect<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        content
            .background(shape.fill(Color.white.opacity(tint == nil ? 0.07 : 0)))
            .glassEffect(style, in: shape)
    }

    private var style: Glass {
        var g = Glass.regular
        if let tint = tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}

private struct FrostedGlassEffect<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?

    func body(content: Content) -> some View {
        content
            .background(shape.fill(tint ?? Color.white.opacity(0.07)))
            .background(shape.fill(.ultraThinMaterial))
            .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4)
    }
}

/// True when the old frosted fallbacks are in use (before iOS 26).
enum GlassSupport {
    static var isLiquid: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

/// Safe-area insets of the key window, for the few layouts that sit partly inside them.
@MainActor
enum ScreenInsets {
    static var current: UIEdgeInsets {
        if Demo.off("insets") { return UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0) }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        return window?.safeAreaInsets ?? UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
    }

    /// Distance from the bottom safe-area edge to the floating tab bar: it sits 21pt above the screen edge,
    /// partly inside the home-indicator area, the way iOS 26 tab bars do.
    static var tabBarBottomPadding: CGFloat {
        let bottom = current.bottom
        return bottom > 0 ? 21 - bottom : 10
    }
}

// MARK: - Living flame (streak)

enum FlameStyle {
    /// Deep indigo tips, used on the progress card.
    case deep
    /// Lighter lavender, used for the small header badge.
    case soft

    var outer: [Gradient.Stop] {
        switch self {
        case .deep:
            return [
                .init(color: Color(hex: 0x2B2066), location: 0),
                .init(color: Color(hex: 0x4A3BA8), location: 0.27),
                .init(color: Color(hex: 0x9784F2), location: 0.48),
                .init(color: Color(hex: 0xC3B5FF), location: 0.66),
                .init(color: Color(hex: 0xA897F0, opacity: 0.55), location: 0.86),
                .init(color: Color(hex: 0x8E7EDC, opacity: 0), location: 1),
            ]
        case .soft:
            return [
                .init(color: Color(hex: 0x6650D4), location: 0),
                .init(color: Color(hex: 0x927DF0), location: 0.38),
                .init(color: Color(hex: 0xC2B5FB), location: 0.74),
                .init(color: Color(hex: 0xE4DDFF, opacity: 0.55), location: 1),
            ]
        }
    }

    var inner: [Gradient.Stop] {
        switch self {
        case .deep:
            return [
                .init(color: Color(hex: 0xC2B3FF, opacity: 0.95), location: 0),
                .init(color: Color(hex: 0xE4DCFF, opacity: 0.8), location: 0.5),
                .init(color: Color(hex: 0xFFFFFF, opacity: 0), location: 1),
            ]
        case .soft:
            return [
                .init(color: Color(hex: 0xD9D0FF), location: 0),
                .init(color: Color(hex: 0xF1EDFF), location: 0.6),
                .init(color: Color(hex: 0xFFFFFF, opacity: 0.3), location: 1),
            ]
        }
    }

    var ember: Color { Color(hex: 0x9D89F6) }
}

/// A flame that flickers, breathes and lets off embers. Respects Reduce Motion.
struct LivingFlame: View {
    var height: CGFloat
    var aspect: CGFloat = 0.9
    var style: FlameStyle = .deep
    var embers: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let width = height * aspect
        let flame = CGSize(width: width, height: height)
        let still = reduceMotion
        let painter = FlamePainter(style: style, embers: embers)
        Group {
            if Demo.off("motion") {
                Canvas { context, size in
                    painter.draw(&context, canvas: size, flame: flame, t: 0.6)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
                    let t = still ? 0.6 : timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        painter.draw(&context, canvas: size, flame: flame, t: t)
                    }
                }
            }
        }
        .frame(width: width * 1.7, height: height * 1.7)
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct FlamePainter {
    let style: FlameStyle
    let embers: Bool

    func draw(_ ctx: inout GraphicsContext, canvas: CGSize, flame: CGSize, t: Double) {
        let ox = (canvas.width - flame.width) / 2
        let oy = (canvas.height - flame.height) / 2
        let w = flame.width
        let h = flame.height
        let breathe = CGFloat(sin(t * 2.3))
        let sy = 1 + 0.03 * breathe
        let sx = 1 - 0.018 * breathe
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + (0.5 + (x - 0.5) * sx) * w, y: oy + (1 - (1 - y) * sy) * h)
        }

        let outer = FlamePainter.shape(t: t, amp: 1, map: p)
        ctx.fill(outer, with: .linearGradient(Gradient(stops: style.outer), startPoint: p(0.5, -0.03), endPoint: p(0.5, 1)))

        let inner = FlamePainter.shape(t: t + 0.9, amp: 0.8) { x, y in p(0.15 + 0.70 * x, 0.38 + 0.62 * y) }
        ctx.fill(inner, with: .linearGradient(Gradient(stops: style.inner), startPoint: p(0.5, 0.36), endPoint: p(0.5, 1)))

        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: max(0.8, w * 0.05)))
            let core = FlamePainter.shape(t: t + 1.7, amp: 0.6) { x, y in p(0.32 + 0.36 * x, 0.62 + 0.38 * y) }
            layer.fill(core, with: .color(Color.white.opacity(style == .deep ? 0.22 : 0.42)))
        }

        let glint = 0.5 + 0.5 * sin(t * 3.1)
        let gr = max(0.7, w * 0.045)
        let gp = p(0.8, 0.36)
        ctx.fill(Path(ellipseIn: CGRect(x: gp.x - gr, y: gp.y - gr, width: gr * 2, height: gr * 2)),
                 with: .color(Color.white.opacity(0.3 + 0.55 * glint)))

        guard embers else { return }
        for i in 0..<2 {
            let phase = (t / 2.4 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let side: CGFloat = i == 0 ? 0.36 : 0.68
            let x = side + 0.05 * CGFloat(sin(t * 1.9 + Double(i) * 2.4))
            let y = 0.12 - CGFloat(phase) * 0.42
            let alpha = sin(phase * Double.pi)
            let r = max(0.8, w * 0.055 * (1 - 0.4 * CGFloat(phase)))
            let c = p(x, y)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                     with: .color(style.ember.opacity(alpha)))
        }
    }

    /// The flame outline in a unit box: a rounded base, a small left tip and a taller right tip.
    static func shape(t: Double, amp: CGFloat, map: (CGFloat, CGFloat) -> CGPoint) -> Path {
        let a = CGFloat(sin(t * 2.6)) * amp
        let b = CGFloat(sin(t * 3.4 + 1.3)) * amp
        let c = CGFloat(sin(t * 2.1 + 2.2)) * amp
        let ltx: CGFloat = 0.2 + 0.025 * a
        let lty: CGFloat = 0.15 - 0.035 * b
        let rtx: CGFloat = 0.79 + 0.03 * c
        let rty: CGFloat = 0 - 0.035 * a
        let vx: CGFloat = 0.48 + 0.02 * c
        let vy: CGFloat = 0.33 + 0.03 * b
        var path = Path()
        path.move(to: map(0.5, 1))
        path.addCurve(to: map(0.01, 0.7), control1: map(0.16, 1), control2: map(0.01, 0.9))
        path.addCurve(to: map(ltx, lty), control1: map(0.01, 0.46), control2: map(ltx - 0.12, lty + 0.14))
        path.addCurve(to: map(vx, vy), control1: map(ltx + 0.06, lty + 0.03), control2: map(vx - 0.1, vy - 0.02))
        path.addCurve(to: map(rtx, rty), control1: map(vx + 0.1, vy - 0.02), control2: map(rtx - 0.1, rty + 0.1))
        path.addCurve(to: map(0.99, 0.68), control1: map(rtx + 0.12, rty + 0.12), control2: map(0.99, 0.42))
        path.addCurve(to: map(0.5, 1), control1: map(0.99, 0.9), control2: map(0.84, 1))
        path.closeSubpath()
        return path
    }
}

// MARK: - Living orb (completed tasks)

enum OrbTone {
    /// Deep teal, used on the progress card.
    case teal
    /// Silvery blue-grey, used for the small header badge.
    case silver

    var stops: [Gradient.Stop] {
        switch self {
        case .teal:
            return [
                .init(color: Color(hex: 0xE4F6F2), location: 0),
                .init(color: Color(hex: 0xA6D9D3), location: 0.14),
                .init(color: Color(hex: 0x5BA3A1), location: 0.4),
                .init(color: Color(hex: 0x2C787C), location: 0.72),
                .init(color: Color(hex: 0x1A4A50), location: 1),
            ]
        case .silver:
            return [
                .init(color: Color(hex: 0xF1F6F6), location: 0),
                .init(color: Color(hex: 0xD2E0E1), location: 0.16),
                .init(color: Color(hex: 0x9FB7BA), location: 0.42),
                .init(color: Color(hex: 0x6C8C91), location: 0.74),
                .init(color: Color(hex: 0x46646A), location: 1),
            ]
        }
    }

    var star: Color {
        switch self {
        case .teal: return Color(hex: 0x1C585C)
        case .silver: return Color(hex: 0x2F5F66)
        }
    }

    var glint: Double {
        switch self {
        case .teal: return 0.38
        case .silver: return 0.5
        }
    }
}

/// A sphere that slowly turns: its highlight drifts, sparkles ride across it and twinkles pop around it.
struct LivingOrb: View {
    var size: CGFloat
    var tone: OrbTone = .teal
    var twinkles: Bool = true
    /// Fades the lower part into this color, so a number can sit on top of it.
    var fade: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion
        let painter = OrbPainter(tone: tone, twinkles: twinkles, fade: fade)
        let diameter = size
        Group {
            if Demo.off("motion") {
                Canvas { context, canvas in
                    painter.draw(&context, canvas: canvas, diameter: diameter, t: 1.0)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
                    let t = still ? 1.0 : timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, canvas in
                        painter.draw(&context, canvas: canvas, diameter: diameter, t: t)
                    }
                }
            }
        }
        .frame(width: size * 1.8, height: size * 1.8)
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct OrbPainter {
    let tone: OrbTone
    let twinkles: Bool
    let fade: Color?

    func draw(_ ctx: inout GraphicsContext, canvas: CGSize, diameter d: CGFloat, t: Double) {
        let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let r = d / 2
        let sphere = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: d, height: d))
        let hx = c.x + r * (0.14 + 0.12 * CGFloat(sin(t * 0.55)))
        let hy = c.y + r * (0.2 + 0.08 * CGFloat(cos(t * 0.41)))
        let fadeColor = fade

        ctx.drawLayer { layer in
            layer.clip(to: sphere)
            layer.fill(sphere, with: .radialGradient(
                Gradient(stops: tone.stops),
                center: CGPoint(x: hx, y: hy), startRadius: 0, endRadius: r * 1.35))
            layer.fill(sphere, with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color.clear, location: 0.68),
                    .init(color: Color(hex: 0x113940, opacity: 0.55), location: 1),
                ]),
                center: c, startRadius: 0, endRadius: r))
            for i in 0..<2 {
                let theta = t * 0.45 + Double(i) * Double.pi
                let front = CGFloat(cos(theta))
                if front < -0.2 { continue }
                let x = c.x + r * 0.55 * CGFloat(sin(theta))
                let y = c.y - r * (i == 0 ? 0.16 : -0.06)
                let s = r * (i == 0 ? 0.3 : 0.2) * (0.75 + 0.25 * front)
                let star = OrbPainter.star(center: CGPoint(x: x, y: y), radius: s, rotation: t * 0.35 + Double(i))
                layer.fill(star, with: .color(tone.star.opacity(Double(0.25 + 0.65 * max(0, front)))))
            }
            if let fadeColor = fadeColor {
                layer.fill(sphere, with: .linearGradient(
                    Gradient(stops: [
                        .init(color: fadeColor.opacity(0), location: 0.5),
                        .init(color: fadeColor.opacity(0.94), location: 1),
                    ]),
                    startPoint: CGPoint(x: c.x, y: c.y - r), endPoint: CGPoint(x: c.x, y: c.y + r)))
            }
        }

        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: max(0.6, r * 0.1)))
            let gr = r * 0.22
            layer.fill(Path(ellipseIn: CGRect(x: hx - gr, y: hy - gr * 0.8, width: gr * 2, height: gr * 1.6)),
                       with: .color(Color.white.opacity(tone.glint)))
        }

        guard twinkles else { return }
        let spots: [(angle: Double, distance: CGFloat, scale: CGFloat)] = [
            (-0.9, 1.34, 0.3), (0.35, 1.3, 0.22), (2.3, 1.38, 0.26), (3.6, 1.26, 0.2),
        ]
        for (i, spot) in spots.enumerated() {
            let pulse = max(0, sin(t * 1.5 + Double(i) * 1.7))
            if pulse < 0.02 { continue }
            let px = c.x + r * spot.distance * CGFloat(cos(spot.angle))
            let py = c.y + r * spot.distance * CGFloat(sin(spot.angle))
            let s = r * spot.scale * CGFloat(pulse)
            ctx.fill(OrbPainter.star(center: CGPoint(x: px, y: py), radius: s, rotation: 0),
                     with: .color(Color(hex: 0xBDEBE6).opacity(0.9)))
        }
    }

    static func star(center: CGPoint, radius r: CGFloat, rotation: Double) -> Path {
        let k = r * 0.18
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: k, y: -k))
        p.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: k, y: k))
        p.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -k, y: k))
        p.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -k, y: -k))
        p.closeSubpath()
        let turn = CGAffineTransform(rotationAngle: CGFloat(rotation))
        return p.applying(turn.concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
    }
}

// MARK: - Small motion helpers

/// Gently floats a view up and down.
struct Floating: ViewModifier {
    var amplitude: CGFloat = 3
    var period: Double = 4.5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                content.offset(y: amplitude * CGFloat(sin(t * 2 * Double.pi / period)))
            }
        }
    }
}

/// matchedGeometryEffect that can be switched off in screenshot mode (`-demoOff-matched YES`).
struct MatchedPill: ViewModifier {
    let id: String
    let namespace: Namespace.ID

    @ViewBuilder
    func body(content: Content) -> some View {
        if Demo.off("matched") {
            content
        } else {
            content.matchedGeometryEffect(id: id, in: namespace)
        }
    }
}
