import SwiftUI

struct OrbPalette {
    let colors: [Color]
    let swirl: Color
    let glow: Color
    let shade: Color

    static let all: [OrbPalette] = [
        // Spark — lilac pearl
        OrbPalette(colors: [Color(hex: 0xF7EEEE), Color(hex: 0xE6DCEB), Color(hex: 0xCDC4DE)],
                   swirl: Color(hex: 0x8B7AE6), glow: Color(hex: 0x7D67E0), shade: Color(hex: 0xA996E8)),
        // Ember — peach & coral
        OrbPalette(colors: [Color(hex: 0xFFF1E7), Color(hex: 0xF8CDB8), Color(hex: 0xE59B8D)],
                   swirl: Color(hex: 0xD45F5A), glow: Color(hex: 0xF08A6A), shade: Color(hex: 0xE07A74)),
        // Moonrise — silver blue
        OrbPalette(colors: [Color(hex: 0xF4F7FB), Color(hex: 0xD6E0F0), Color(hex: 0xA9B8D6)],
                   swirl: Color(hex: 0x5E7BC4), glow: Color(hex: 0x7F9BE0), shade: Color(hex: 0x8EA2D8)),
        // Comet — teal & mint
        OrbPalette(colors: [Color(hex: 0xEFFBF7), Color(hex: 0xBFE8DC), Color(hex: 0x7FC3B6)],
                   swirl: Color(hex: 0x2E8C86), glow: Color(hex: 0x4FC1B5), shade: Color(hex: 0x5DAFA5)),
        // Nebula — pink & violet
        OrbPalette(colors: [Color(hex: 0xFFF0F7), Color(hex: 0xF0C6E2), Color(hex: 0xB98BD6)],
                   swirl: Color(hex: 0x9B4FC9), glow: Color(hex: 0xC774E0), shade: Color(hex: 0xB07AD6)),
        // Aurora — green & cyan
        OrbPalette(colors: [Color(hex: 0xF1FFF2), Color(hex: 0xC6F0C9), Color(hex: 0x86D3C4)],
                   swirl: Color(hex: 0x2F9E78), glow: Color(hex: 0x5FE0A8), shade: Color(hex: 0x5BC6A0)),
        // Supernova — gold & orange
        OrbPalette(colors: [Color(hex: 0xFFF9E8), Color(hex: 0xFBE1A0), Color(hex: 0xF2A65A)],
                   swirl: Color(hex: 0xD9772B), glow: Color(hex: 0xF5B04A), shade: Color(hex: 0xE8943C)),
        // Full Orbit — deep cosmic
        OrbPalette(colors: [Color(hex: 0xE9E6FF), Color(hex: 0xA79BF0), Color(hex: 0x5446B8)],
                   swirl: Color(hex: 0xFFFFFF), glow: Color(hex: 0x7A66F0), shade: Color(hex: 0x3A2E96)),
    ]

    static func of(_ index: Int) -> OrbPalette { all[max(0, min(all.count - 1, index))] }
}

/// Marbled sphere used for milestones. When `spinning`, the marbling slowly turns and the orb floats.
struct OrbView: View {
    var palette: OrbPalette
    var size: CGFloat
    var seed: Int = 0
    var glow: Bool = true
    var spinning: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if spinning && !reduceMotion && !Demo.off("motion") {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                sphere(turn: t * 9, shine: t)
                    .offset(y: size * 0.035 * CGFloat(sin(t * 1.35)))
            }
        } else {
            sphere(turn: 0, shine: 0)
        }
    }

    private func sphere(turn: Double, shine: Double) -> some View {
        let hx = 0.7 + 0.06 * CGFloat(sin(shine * 0.6))
        let hy = 0.8 + 0.04 * CGFloat(cos(shine * 0.45))
        return ZStack {
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: palette.colors),
                                     center: UnitPoint(x: 0.66, y: 0.74),
                                     startRadius: 0,
                                     endRadius: size * 0.8))
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [palette.shade.opacity(0), palette.shade.opacity(0.5)]),
                                     center: UnitPoint(x: 0.42, y: 0.58),
                                     startRadius: size * 0.2,
                                     endRadius: size * 0.68))
            swirls
                .rotationEffect(.degrees(turn))
            SpeckShape(seed: seed + 3, count: 24)
                .fill(Color.white.opacity(0.9))
                .rotationEffect(.degrees(turn))
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0)]),
                                     center: UnitPoint(x: hx, y: hy),
                                     startRadius: 0,
                                     endRadius: size * 0.36))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .background(
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [palette.glow.opacity(0.6), palette.glow.opacity(0)]),
                                     center: .center,
                                     startRadius: size * 0.4,
                                     endRadius: size * 0.85))
                .frame(width: size * 1.7, height: size * 1.7)
                .opacity(glow ? 1 : 0)
                .allowsHitTesting(false)
        )
    }

    private var swirls: some View {
        ZStack {
            SwirlShape()
                .stroke(palette.swirl.opacity(0.22), lineWidth: max(2, size * 0.06))
                .blur(radius: size * 0.02)
            SwirlShape()
                .stroke(palette.swirl.opacity(0.9), lineWidth: max(0.8, size * 0.012))
            SwirlShape(offset: 0.035)
                .stroke(palette.swirl.opacity(0.5), lineWidth: max(0.6, size * 0.008))
        }
        .rotationEffect(.degrees(Double(seed % 6) * 47))
    }
}

struct SwirlShape: Shape {
    var offset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let o = offset
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x + o) * w, y: rect.minY + (y + o) * h)
        }
        var path = Path()
        path.move(to: p(-0.1, 0.30))
        path.addCurve(to: p(1.1, 0.12), control1: p(0.25, 0.05), control2: p(0.62, 0.52))
        path.move(to: p(0.30, -0.05))
        path.addCurve(to: p(0.86, 0.62), control1: p(0.95, 0.05), control2: p(1.05, 0.50))
        path.addCurve(to: p(0.42, 0.30), control1: p(0.62, 0.70), control2: p(0.40, 0.48))
        path.move(to: p(-0.1, 0.58))
        path.addCurve(to: p(0.5, 0.80), control1: p(0.18, 0.40), control2: p(0.30, 0.82))
        path.addCurve(to: p(0.95, 1.1), control1: p(0.68, 0.78), control2: p(0.78, 1.0))
        path.move(to: p(0.05, 0.86))
        path.addCurve(to: p(0.62, 1.06), control1: p(0.30, 0.88), control2: p(0.42, 1.02))
        return path
    }
}

struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &* 6364136223846793005 &+ 1442695040888963407
    }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        var z = state
        z = (z ^ (z >> 33)) &* 0xff51afd7ed558ccd
        z = z ^ (z >> 33)
        return z
    }

    mutating func unit() -> CGFloat {
        CGFloat(Double(next() >> 11) / 9007199254740992.0)
    }
}

struct SpeckShape: Shape {
    var seed: Int
    var count: Int

    func path(in rect: CGRect) -> Path {
        var rng = SeededRandom(seed: UInt64(max(0, seed) + 1))
        var path = Path()
        for _ in 0..<count {
            let x = rng.unit()
            let y = rng.unit()
            let r = (0.004 + rng.unit() * 0.008) * rect.width
            path.addEllipse(in: CGRect(x: rect.minX + x * rect.width - r, y: rect.minY + y * rect.height - r, width: r * 2, height: r * 2))
        }
        return path
    }
}

/// Four-point twinkle.
struct Sparkle4: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let k = r * 0.16
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}

struct LockedOrb: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [Color(hex: 0x4A4A4E), Color(hex: 0x2A2A2D), Color(hex: 0x1A1A1C)]),
                                     center: UnitPoint(x: 0.45, y: 0.38),
                                     startRadius: 0,
                                     endRadius: size * 0.62))
            Sparkle4()
                .fill(Color(hex: 0x76767B))
                .frame(width: size * 0.42, height: size * 0.42)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.6), radius: 6, x: 0, y: 3)
    }
}

/// Round glass button on the right of the tab bar: opens the brain-dump planner.
/// The orb inside slowly swirls and its sparkles twinkle.
struct PlannerOrbGlyph: View {
    var size: CGFloat = 62

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion || Demo.off("motion")
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { timeline in
            let t = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .fill(RadialGradient(gradient: Gradient(colors: [Color(hex: 0xEDE7FF), Color(hex: 0xA58EFA), Color(hex: 0x6A4FE0)]),
                                         center: UnitPoint(x: 0.36 + 0.1 * CGFloat(cos(t * 0.8)), y: 0.32 + 0.1 * CGFloat(sin(t * 0.8))),
                                         startRadius: 0,
                                         endRadius: size * 0.55))
                    .frame(width: size * 0.78, height: size * 0.78)
                    .shadow(color: Color(hex: 0x8F75F5).opacity(0.5 + 0.15 * sin(t * 1.4)), radius: 9 + 3 * CGFloat(sin(t * 1.4)))
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.31, weight: .semibold))
                    .foregroundColor(.white)
                    .scaleEffect(1 + 0.09 * CGFloat(max(0, sin(t * 2.1))))
                    .rotationEffect(.degrees(6 * sin(t * 1.05)))
            }
            .frame(width: size, height: size)
        }
        .liquidGlass(in: Circle())
    }
}
