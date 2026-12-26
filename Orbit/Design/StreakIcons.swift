import SwiftUI
import UIKit

// The eight milestone icons. Each one is a plain function of time, drawn in a box from -1.55 to 1.55:
//   t = seconds, a = seconds since it was unlocked.
// Nothing is kept between frames. The Windows app draws the same maths (streakIcons.ts).
//
// At night the icons are made of light: every glow adds to what's behind it. On a white page there's nothing left to add,
// so by day they're painted in deeper colours instead. `c.ink(night, day)` picks the colour for the page that's showing.

// MARK: - Small maths

private let tau = Double.pi * 2

private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
private func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
private func fract(_ x: Double) -> Double { x - floor(x) }
/// Eases from 0 at `a` to 1 at `b`. `a` may be the larger one.
private func ease(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let k = clamp((x - a) / (b - a))
    return k * k * (3 - 2 * k)
}
private func out(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
/// Overshoots a little before it settles on 1.
private func back(_ x: Double) -> Double {
    let k = clamp(x) - 1
    return 1 + 2.7 * k * k * k + 1.7 * k * k
}
private func hash(_ i: Double, _ k: Double = 0) -> Double {
    let s = sin(i * 127.1 + k * 311.7 + 1.3)
    return fract(s * 43758.5453)
}
private func noise(_ x: Double, _ k: Double = 0) -> Double {
    let i = floor(x)
    let f = x - i
    return mix(hash(i, k), hash(i + 1, k), f * f * (3 - 2 * f))
}

private struct Tone {
    let r: Double, g: Double, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    func a(_ opacity: Double) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: clamp(opacity))
    }
}
private func hex(_ v: UInt32) -> Color { Color(hex: v) }
private let white = Tone(255, 255, 255)

private typealias Stop = (Double, Color)

// MARK: - A pen

/// Wraps SwiftUI's drawing context: a path is built up, then filled or stroked.
private final class Pen {
    private var g: GraphicsContext
    private var saved: [GraphicsContext] = []
    private var path = Path()
    /// One screen pixel, in box units.
    let px: Double
    /// Drawn small, icons drop their finest details.
    let small: Bool
    /// The page behind it is light.
    let day: Bool

    init(_ context: GraphicsContext, size: Double, day: Bool) {
        g = context
        self.day = day
        let scale = size / (StreakArt.box * 2)
        px = 1 / scale
        small = px > 0.03
        g.translateBy(x: size / 2, y: size / 2)
        g.scaleBy(x: scale, y: scale)
    }

    func save() { saved.append(g) }
    func restore() { if let last = saved.popLast() { g = last } }
    /// Adds light to what's already there.
    func add() { g.blendMode = day ? .normal : .plusLighter }
    func over() { g.blendMode = .normal }
    func ink<T>(_ night: T, _ byDay: T) -> T { day ? byDay : night }
    func alpha(_ a: Double) { g.opacity = clamp(a) }
    func translate(_ x: Double, _ y: Double) { g.translateBy(x: x, y: y) }
    func rotate(_ a: Double) { g.rotate(by: .radians(a)) }
    func scale(_ s: Double) { g.scaleBy(x: s, y: s) }

    func begin() { path = Path() }
    func move(_ x: Double, _ y: Double) { path.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: Double, _ y: Double) { path.addLine(to: CGPoint(x: x, y: y)) }
    func curve(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) {
        path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
    }
    func close() { path.closeSubpath() }
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { path.addRect(CGRect(x: x, y: y, width: w, height: h)) }
    func circle(_ x: Double, _ y: Double, _ r: Double) {
        guard r > 0 else { return }
        path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, turn: Double = 0) {
        guard rx > 0, ry > 0 else { return }
        let spin = CGAffineTransform(translationX: x, y: y).rotated(by: turn)
        path.addEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: spin)
    }
    /// Part of an ellipse, from angle `a0` to `a1`, continuing the current path.
    func arc(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ a0: Double, _ a1: Double) {
        let steps = max(2, Int(abs(a1 - a0) / tau * 56))
        for i in 0...steps {
            let b = mix(a0, a1, Double(i) / Double(steps))
            let p = CGPoint(x: x + cos(b) * rx, y: y + sin(b) * ry)
            if path.isEmpty { path.move(to: p) } else { path.addLine(to: p) }
        }
    }
    /// A smooth line through the points.
    func smooth(_ p: [CGPoint], start: Bool = true) {
        if start { path.move(to: p[0]) }
        for i in 1..<(p.count - 1) {
            let half = CGPoint(x: (p[i].x + p[i + 1].x) / 2, y: (p[i].y + p[i + 1].y) / 2)
            path.addQuadCurve(to: half, control: p[i])
        }
        path.addLine(to: p[p.count - 1])
    }

    func fill(_ color: Color) { g.fill(path, with: .color(color)) }
    func fill(_ shading: GraphicsContext.Shading) { g.fill(path, with: shading) }
    func stroke(_ color: Color, _ width: Double, round: Bool = false) { stroke(.color(color), width, round: round) }
    func stroke(_ shading: GraphicsContext.Shading, _ width: Double, round: Bool = false) {
        g.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: round ? .round : .butt, lineJoin: round ? .round : .miter))
    }
    func clip() { g.clip(to: path) }

    func linear(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ stops: [Stop]) -> GraphicsContext.Shading {
        .linearGradient(Pen.gradient(stops), startPoint: CGPoint(x: x0, y: y0), endPoint: CGPoint(x: x1, y: y1))
    }
    func radial(_ x: Double, _ y: Double, _ r0: Double, _ r1: Double, _ stops: [Stop]) -> GraphicsContext.Shading {
        .radialGradient(Pen.gradient(stops), center: CGPoint(x: x, y: y), startRadius: r0, endRadius: r1)
    }
    static func gradient(_ stops: [Stop]) -> Gradient {
        Gradient(stops: stops.map { Gradient.Stop(color: $0.1, location: $0.0) })
    }

    /// Soft round light.
    func dot(_ x: Double, _ y: Double, _ r: Double, _ tone: Tone, _ a: Double) {
        guard a > 0.004, r > 0 else { return }
        let falloff: [Double] = [0, 0.12, 0.25, 0.4, 0.55, 0.75, 1]
        let light = Gradient(stops: falloff.map { Gradient.Stop(color: tone.a(pow(1 - $0, 2.2)), location: $0) })
        g.opacity = clamp(a)
        g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
               with: .radialGradient(light, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        g.opacity = 1
    }

    /// A four-point star. `w` is how fat its waist is.
    func star(_ x: Double, _ y: Double, _ r: Double, _ w: Double, turn: Double = 0, _ color: Color) {
        guard r > 0 else { return }
        var p = Path()
        p.move(to: CGPoint(x: x + cos(turn) * r, y: y + sin(turn) * r))
        for k in 0..<4 {
            let a = turn + Double(k) * Double.pi / 2
            let b = a + Double.pi / 4
            let n = a + Double.pi / 2
            p.addQuadCurve(to: CGPoint(x: x + cos(n) * r, y: y + sin(n) * r),
                           control: CGPoint(x: x + cos(b) * r * w, y: y + sin(b) * r * w))
        }
        p.closeSubpath()
        g.fill(p, with: .color(color))
    }

    func resolve(_ image: Image) -> GraphicsContext.ResolvedImage { g.resolve(image) }
    /// One ray of light: its foot stands on (x, y) and its tip leans over by `lean`.
    func ray(_ image: GraphicsContext.ResolvedImage, x: Double, y: Double, width: Double, height: Double, lean: Double, alpha: Double) {
        var c = g
        c.opacity = clamp(alpha)
        c.concatenate(CGAffineTransform(a: width, b: 0, c: -lean, d: height, tx: x + lean, ty: y - height))
        c.draw(image, in: CGRect(x: -0.5, y: 0, width: 1, height: 1))
    }

    func twinkles(_ t: Double, _ list: [(Double, Double, Double)], _ tone: Tone, _ a: Double) {
        add()
        for (i, s) in list.enumerated() {
            let wave = 0.5 + 0.5 * sin(t * 1.7 + Double(i) * 2.4)
            let k = wave * wave * a
            star(s.0, s.1, s.2 * (0.6 + 0.4 * k), 0.16, tone.a(k))
        }
        over()
    }
}

// MARK: - The icons

enum StreakArt {
    static let box: Double = 1.55

    /// A good-looking moment of each icon, for when it stands still. By Milestone.palette.
    private static let stills: [Double] = [3.1, 2.2, 10.4, 2.0, 4.0, 5.0, 12.2, 9.3]
    /// The glow on Progress once a milestone is reached, in dark and in light mode. By Milestone.palette.
    private static let nights: [UInt32] = [0x2F2A80, 0x80261A, 0x24408A, 0x0E5470, 0x701F64, 0x0D5F42, 0x774B10, 0x3E259C]
    private static let days: [UInt32] = [0xB9B1F3, 0xF5A28F, 0xA9BDF6, 0x97D4EB, 0xEDA8E1, 0x98DFBF, 0xF7D093, 0xBDA8F9]

    private static func index(_ i: Int) -> Int { max(0, min(7, i)) }
    static func still(_ icon: Int) -> Double { stills[index(icon)] }
    static func glow(_ icon: Int) -> Color { Color(dark: nights[index(icon)], light: days[index(icon)]) }
    /// The age of an icon that was unlocked long ago.
    static func settled(_ icon: Int) -> Double { 40 + still(icon) }

    /// `day`: the page behind it is light, so it's painted instead of lit.
    static func paint(_ context: GraphicsContext, _ size: CGSize, icon: Int, t: Double, a: Double, day: Bool) {
        let pen = Pen(context, size: Double(min(size.width, size.height)), day: day)
        let age = max(0, a)
        switch index(icon) {
        case 0: spark(pen, t, age)
        case 1: ember(pen, t, age)
        case 2: moonrise(pen, t, age)
        case 3: comet(pen, t, age)
        case 4: nebula(pen, t, age)
        case 5: aurora(pen, t, age)
        case 6: supernova(pen, t, age)
        default: fullOrbit(pen, t, age)
        }
    }

    // MARK: 1 day. A cut crystal star, struck like a match.

    private static func spark(_ c: Pen, _ t: Double, _ a: Double) {
        let e = back(a / 0.55)
        let flick = noise(t * 9, 1)
        let beat = pow(0.5 + 0.5 * sin(t * 2.4), 4)
        let burst = 1 - ease(0, 1.1, a)
        c.add()
        let halo: Double = 0.42 + 0.22 * beat + burst * 0.6
        c.dot(0, 0, 1.35 + burst, Tone(132, 108, 255), halo * min(1, e) * c.ink(1, 0.8))
        let count = Int((c.small ? 12 : 20) * (1 + burst))
        for n in 0..<count {
            let i = Double(n)
            let life = 0.6 + hash(i, 1) * 0.8
            let q = t / life + hash(i, 2)
            let p = fract(q)
            let id = i + floor(q) * 37
            let angle = tau * hash(id, 3)
            let r = 0.24 + out(p) * (0.75 + 0.6 * hash(id, 4))
            let f = (1 - p) * min(1, a * 3)
            let x = cos(angle), y = sin(angle)
            let tail = 0.34 * (1 - p) + 0.05
            let tone = hash(id, 5) > 0.45 ? c.ink(Tone(205, 192, 255), Tone(122, 96, 236)) : c.ink(Tone(255, 240, 214), Tone(246, 160, 40))
            let color = tone.a(f)
            c.begin()
            c.move(x * (r - tail), y * (r - tail))
            c.line(x * r, y * r)
            c.stroke(color, max(0.022, c.px * 1.1), round: true)
            if p > 0.2 { c.star(x * r, y * r, (0.05 + 0.07 * hash(id, 6)) * (0.5 + f), 0.14, turn: angle, color) }
        }
        c.over()
        c.save()
        c.rotate(sin(t * 0.8) * 0.09 + (1 - e) * 2.4)
        c.scale(max(0.001, e * (0.97 + 0.05 * beat + 0.03 * flick)))
        facets(c, t, reach: 0.62, waist: 0.2, turn: Double.pi / 4, c.ink([0xA48FFB, 0x6A50DC, 0x8F78F5, 0x4A36B0], [0x7A5DF0, 0x452AB4, 0x6A4CE6, 0x301C84]))
        facets(c, t, reach: 1.2, waist: 0.3, turn: 0, c.ink([0xF1ECFF, 0x9D86F8, 0xD4CAFF, 0x6A4FE0], [0xB3A0FF, 0x5636D2, 0x7F62F6, 0x35209A]))
        c.restore()
        c.add()
        c.dot(0, 0, (0.2 + 0.06 * beat + 0.5 * burst) * e, white, 0.8 + 0.2 * flick)
        c.dot(0, 0, 0.6 * e, c.ink(Tone(170, 150, 255), white), (0.3 + 0.3 * beat) * c.ink(1, 0.5) + burst)
        c.over()
    }

    /// Four arms, each cut down the middle into a lit side and a dark side.
    private static func facets(_ c: Pen, _ t: Double, reach: Double, waist: Double, turn: Double, _ tones: [UInt32]) {
        for k in 0..<4 {
            for s in [-1.0, 1.0] {
                let an = turn + Double(k) * Double.pi / 2 - Double.pi / 2
                let len = reach * (k % 2 == 1 ? 0.8 : 1)
                let b = an + s * Double.pi / 4
                let lit = 0.5 + 0.5 * cos(an + s * 0.8 + 2.2 + sin(t * 1.2) * 0.5) > 0.5
                let near = hex(tones[lit ? 0 : 1]), far = hex(tones[lit ? 2 : 3])
                let tx = cos(an) * len, ty = sin(an) * len
                let wx = cos(b) * waist, wy = sin(b) * waist
                c.begin()
                c.move(0, 0)
                c.line(wx, wy)
                c.curve(tx * 0.3 + wx * 0.4, ty * 0.3 + wy * 0.4, tx, ty)
                c.close()
                c.fill(c.linear(0, 0, tx, ty, [(0, near), (0.25, near), (1, far)]))
            }
        }
    }

    // MARK: 3 days. A coal that has caught.

    private static let coal: [(Double, Double)] = [(-0.7, 0.02), (-0.56, -0.27), (-0.24, -0.4), (0.12, -0.35), (0.45, -0.38), (0.72, -0.1), (0.66, 0.2), (0.34, 0.4), (-0.1, 0.44), (-0.52, 0.32)]
    private static let cracks: [[(Double, Double)]] = [
        [(-0.62, -0.02), (-0.34, 0.03), (-0.16, -0.1), (0.05, 0.02), (0.3, -0.06), (0.64, 0.04)],
        [(-0.16, -0.1), (-0.24, -0.36)],
        [(0.05, 0.02), (0.0, 0.2), (0.1, 0.4)],
        [(0.3, -0.06), (0.42, -0.34)],
        [(-0.34, 0.03), (-0.42, 0.28)],
        [(0.0, 0.2), (0.36, 0.24), (0.5, 0.28)],
    ]

    private static func ember(_ c: Pen, _ t: Double, _ a: Double) {
        let heat = ease(0, 0.7, a)
        let e = a > 0.45 ? back((a - 0.45) / 0.8) : 0
        let surge = 0.9 + 0.2 * noise(t * 1.6, 4)
        let floorY = 0.72
        c.add()
        c.dot(0, 0.15, 1.5, c.ink(Tone(255, 92, 40), Tone(255, 132, 70)), (0.3 + 0.15 * noise(t * 5, 2)) * heat)
        c.dot(0, 0.6, 1.1, c.ink(Tone(255, 60, 60), Tone(255, 110, 80)), 0.4 * heat)
        c.over()
        if e > 0.01 {
            let h = e * surge
            let side: [Stop] = [(0, hex(0xFF7A2F)), (0.5, hex(0xF0432F)), (1, Tone(168, 24, 60).a(0.25))]
            tongue(c, t, x: -0.34, base: floorY + 0.1, w: 0.27, h: 1.3 * h, k: 1, side)
            tongue(c, t, x: 0.36, base: floorY + 0.1, w: 0.26, h: 1.42 * h, k: 4, side)
            tongue(c, t, x: 0, base: floorY + 0.1, w: 0.47, h: 2.05 * h, k: 2.2,
                   [(0, hex(0xFF8B32)), (0.45, hex(0xFF5A2C)), (0.8, hex(0xE0304A)), (1, Tone(190, 30, 90).a(0.3))])
            tongue(c, t, x: -0.05, base: floorY + 0.1, w: 0.34, h: 1.5 * h, k: 2.9,
                   [(0, hex(0xFFC04A)), (0.6, hex(0xFF8A30)), (1, Tone(255, 100, 40).a(0.5))])
            tongue(c, t, x: 0.05, base: floorY + 0.1, w: 0.22, h: 1.02 * h, k: 3.6,
                   [(0, hex(0xFFF3C4)), (0.6, hex(0xFFD65C)), (1, Tone(255, 190, 70).a(0.6))])
        }
        c.save()
        c.translate(0, floorY)
        for i in 0..<coal.count {
            let p = coal[i], q = coal[(i + 1) % coal.count]
            let up = clamp(0.5 - (p.1 + q.1) * 0.9)
            let k = clamp(up * 0.75 + hash(Double(i), 8) * 0.12)
            let hot = heat * (0.55 + 0.3 * up)
            let color = Tone(mix(28, 74 + 92 * hot, k), mix(18, 34 + 22 * hot, k), mix(22, 36, k)).a(1)
            c.begin()
            c.move(0.02, 0.02)
            c.line(p.0, p.1)
            c.line(q.0, q.1)
            c.close()
            c.fill(color)
            c.stroke(color, 0.012)
        }
        c.add()
        for (i, l) in cracks.enumerated() {
            let g = heat * (0.55 + 0.45 * noise(t * 2.2 + Double(i) * 3, 6))
            c.begin()
            c.move(l[0].0, l[0].1)
            for p in l.dropFirst() { c.line(p.0, p.1) }
            c.stroke(Tone(255, 70, 20).a(0.32 * g), max(0.13, c.px * 0.9), round: true)
            c.stroke(Tone(255, 140, 40).a(0.9 * g), max(0.055, c.px * 0.9), round: true)
            c.stroke(Tone(255, 240, 190).a(g), max(0.02, c.px * 0.9), round: true)
        }
        c.restore()
        c.add()
        for n in 0..<(c.small ? 7 : 16) {
            let i = Double(n)
            let life = 1.5 + hash(i, 1) * 1.6
            let p = fract(t / life + hash(i, 2))
            let sway = sin(t * 2 + i * 1.9) * 0.14 * p
            let x = (hash(i, 3) - 0.5) * 1.1 + sway
            let y = 0.45 - p * 1.85
            let f = min(1, p * 5) * (1 - p) * e
            c.dot(x, y, 0.13, Tone(255, 120, 40), 0.6 * f)
            c.dot(x, y, max(0.05, c.px * 2), c.ink(Tone(255, 226, 160), Tone(240, 84, 20)), 1.2 * f)
        }
        c.over()
    }

    /// One flame, licking upwards from `base`.
    private static func tongue(_ c: Pen, _ t: Double, x: Double, base: Double, w: Double, h: Double, k: Double, _ stops: [Stop]) {
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...12 {
            let v = Double(i) / 12
            let half: Double = w * pow(v + 0.02, 0.42) * pow(1 - v, 0.95) * 1.75
            let slow: Double = sin(v * 3.4 - t * 4.6 + k) * 0.13 * v
            let fast: Double = sin(v * 8 - t * 8.3 + k * 2) * 0.045 * v
            let cx = x + (slow + fast) * h
            left.append(CGPoint(x: cx - half, y: base - h * v))
            right.append(CGPoint(x: cx + half, y: base - h * v))
        }
        c.begin()
        c.smooth(left)
        c.smooth(right.reversed(), start: false)
        c.close()
        c.fill(c.linear(0, base, 0, base - h, stops))
    }

    // MARK: 7 days. The moon climbs out of the sea and runs through its phases.

    private static let craters: [(Double, Double, Double)] = [(0.28, -0.3, 0.17), (-0.2, -0.42, 0.1), (-0.36, 0.02, 0.2), (0.12, 0.12, 0.12), (0.45, 0.14, 0.09), (-0.05, 0.42, 0.15), (0.02, -0.12, 0.06), (-0.5, -0.32, 0.07), (0.36, 0.42, 0.08)]

    private static func moonrise(_ c: Pen, _ t: Double, _ a: Double) {
        let e = out(a / 1.7)
        let r = 0.86, sea = 0.6
        let my = mix(sea + r + 0.1, -0.16, e) + sin(t * 0.9) * 0.025
        let phase = 0.5 + 0.34 * sin(t * 0.5 - 0.3)
        let full = 1 - abs(phase - 0.5) / 0.5
        c.add()
        c.dot(0, my, 1.55, Tone(120, 152, 255), (0.32 + 0.28 * full) * e * c.ink(1, 0.75))
        c.over()
        let few = [(-1.12, -0.86, 0.16), (1.14, -0.62, 0.13)]
        let many = [(-1.12, -0.9, 0.15), (1.16, -0.66, 0.12), (0.94, -1.14, 0.08), (-1.24, -0.12, 0.08), (1.26, 0.12, 0.07), (-0.72, -1.24, 0.07)]
        c.twinkles(t, c.small ? few : many, c.ink(Tone(214, 226, 255), Tone(96, 124, 222)), e)
        c.save()
        c.begin()
        c.rect(-2, -2, 4, 2 + sea)
        c.clip()
        c.translate(0, my)
        c.save()
        c.rotate(-0.42)
        c.begin()
        c.circle(0, 0, r)
        let dark: [UInt32] = c.ink([0x0D1126, 0x141A36, 0x2C3768], [0x5470CF, 0x4661C2, 0x3650AE])
        c.fill(c.radial(0.1, 0.1, 0.1, r, [(0, hex(dark[0])), (0.86, hex(dark[1])), (1, hex(dark[2]))]))
        // The lit part: half the edge of the disc, and back along the line between day and night.
        let k = cos(tau * phase)
        let side: Double = phase < 0.5 ? 1 : -1
        c.begin()
        c.arc(0, 0, side * r, r, -Double.pi / 2, Double.pi / 2)
        c.arc(0, 0, side * k * r, r, Double.pi / 2, -Double.pi / 2)
        c.close()
        c.clip()
        c.begin()
        c.rect(-1, -1, 2, 2)
        let lit: [UInt32] = c.ink([0xEAF0FF, 0xB9C8F4, 0x7F93DC], [0xFFFAF0, 0xFFE9B8, 0xF6C667])
        c.fill(c.radial(-0.2, -0.3, 0.05, 1.5, [(0, hex(0xFFFFFF)), (0.35, hex(lit[0])), (0.7, hex(lit[1])), (1, hex(lit[2]))]))
        let rim = c.ink(Tone(112, 132, 200), Tone(222, 160, 70)), bowl = c.ink(Tone(214, 224, 255), Tone(255, 246, 222)), dust = c.ink(Tone(150, 168, 226), Tone(244, 204, 130))
        for q in craters {
            c.begin()
            c.circle(q.0, q.1, q.2)
            c.fill(rim.a(0.42))
            c.begin()
            c.circle(q.0 + q.2 * 0.16, q.1 + q.2 * 0.18, q.2 * 0.84)
            c.fill(bowl.a(0.75))
            c.begin()
            c.circle(q.0 + q.2 * 0.05, q.1 + q.2 * 0.05, q.2 * 0.68)
            c.fill(dust.a(0.45))
        }
        c.restore()
        // Clouds crossing the face.
        for (i, q) in [(0.15, 0.2, 0.52), (0.62, 0.42, 0.42)].enumerated() {
            let x = mix(-1.35, 1.35, fract(t * (0.04 + Double(i) * 0.014) + q.0))
            let y = q.1, w = q.2
            let f = ease(1.3, 0.75, abs(x)) * 0.9
            let vapour = c.ink(Tone(36, 45, 98), Tone(168, 188, 248))
            let clear = vapour.a(0), thick = vapour.a(f)
            let cloud = c.linear(x - w, 0, x + w, 0, [(0, clear), (0.3, thick), (0.7, thick), (1, clear)])
            c.begin()
            c.ellipse(x, y, w, 0.055)
            c.fill(cloud)
            c.begin()
            c.ellipse(x - w * 0.15, y - 0.06, w * 0.5, 0.06)
            c.fill(cloud)
            c.begin()
            c.ellipse(x + w * 0.22, y - 0.035, w * 0.36, 0.045)
            c.fill(cloud)
        }
        c.restore()
        // The path of light on the water.
        c.add()
        c.dot(0, sea + 0.06, 0.95, Tone(150, 180, 255), 0.38 * e)
        let rows = c.small ? 4 : 7
        for n in 0..<rows {
            let j = Double(n)
            let v = j / Double(rows - 1)
            let y = sea + 0.04 + v * 0.74
            let wave = sin(t * 1.9 + j * 1.7)
            let w = (0.98 - 0.72 * v) * (0.82 + 0.18 * wave) * e
            let x = sin(t * 1.1 + j * 2.3) * 0.07
            let gap = 0.12 + 0.09 * sin(t * 1.4 + j * 3.1)
            let cut = (hash(j, 3) - 0.5) * 0.9 * w
            c.begin()
            c.move(x - w, y)
            if n > 0 && w > 0.3 {
                c.line(x + cut - gap, y)
                c.move(x + cut + gap, y)
            }
            c.line(x + w, y)
            let tone = n % 2 == 1 ? c.ink(Tone(176, 196, 255), Tone(120, 150, 244)) : c.ink(Tone(236, 242, 255), Tone(70, 100, 206))
            c.stroke(tone.a(mix(0.95, 0.4, v) * (0.75 + 0.25 * wave)), max(mix(0.045, 0.075, v), c.px), round: true)
        }
        c.over()
    }

    // MARK: 14 days. A comet at full speed, with both of its tails.

    private static func comet(_ c: Pen, _ t: Double, _ a: Double) {
        let e = out(a / 0.9)
        let surge = pow(0.5 + 0.5 * sin(t * 0.95), 6)
        let speed = 1 + surge * 0.6
        c.save()
        c.rotate(-Double.pi / 4)
        c.add()
        for n in 0..<(c.small ? 4 : 9) {
            let i = Double(n)
            let p = fract(t * (0.7 + hash(i, 1) * 0.7) + hash(i, 2))
            let x = mix(-1.4, 1.5, p)
            let y = (hash(i, 3) - 0.5) * 2.1
            c.begin()
            c.move(x, y)
            c.line(x + 0.28 + 0.2 * surge, y)
            c.stroke(c.ink(Tone(170, 215, 255), Tone(60, 150, 214)).a(0.5 * ease(1.5, 0.9, sqrt(x * x + y * y)) * e), max(0.014, c.px * 0.8), round: true)
        }
        c.translate(mix(2.6, -0.82, e) + sin(t * 13) * 0.008 * speed, sin(t * 1.7) * 0.03)
        let len = 2.25 * e
        c.dot(0.25, 0, 1.15, Tone(60, 190, 235), c.ink(0.5, 0.34))
        c.dot(0.9, 0, 0.95, Tone(70, 110, 255), c.ink(0.28, 0.16))
        // Dust tail, broad and curling; then the ion tail, straight and thin.
        if len > 0.05 {
            let dust: [Stop] = c.ink([(0, Tone(38, 170, 196).a(0.75)), (0.5, Tone(38, 120, 220).a(0.35)), (1, Tone(80, 60, 220).a(0))],
                                     [(0, Tone(16, 140, 196).a(0.85)), (0.5, Tone(44, 104, 224).a(0.55)), (1, Tone(92, 70, 230).a(0))])
            let green: [Stop] = c.ink([(0, Tone(80, 235, 225).a(0.8)), (0.6, Tone(50, 170, 220).a(0.3)), (1, Tone(40, 120, 220).a(0))],
                                      [(0, Tone(20, 190, 206).a(0.9)), (0.6, Tone(24, 150, 216).a(0.5)), (1, Tone(40, 120, 220).a(0))])
            let blue: [Stop] = c.ink([(0, Tone(120, 170, 255).a(0.8)), (0.6, Tone(120, 110, 255).a(0.4)), (1, Tone(140, 90, 255).a(0))],
                                     [(0, Tone(66, 120, 240).a(0.85)), (0.6, Tone(100, 84, 240).a(0.55)), (1, Tone(140, 90, 255).a(0))])
            let ion: [Stop] = c.ink([(0, Tone(225, 255, 255).a(0.95)), (0.45, Tone(120, 230, 255).a(0.5)), (1, Tone(110, 150, 255).a(0))],
                                    [(0, Tone(214, 248, 255).a(0.95)), (0.45, Tone(110, 214, 246).a(0.7)), (1, Tone(110, 150, 255).a(0))])
            tail(c, t, len, dy: 0, w: 0.4, bend: 0.14, speed: 5, k: 0, dust)
            tail(c, t, len, dy: 0.16, w: 0.17, bend: 0.12, speed: 6, k: 2, green)
            tail(c, t, len, dy: -0.17, w: 0.14, bend: -0.08, speed: 7, k: 4, blue)
            tail(c, t, len, dy: -0.03, w: 0.2, bend: 0.02, speed: 8, k: 1, ion)
        }
        for n in 0..<(c.small ? 8 : 26) {
            let i = Double(n)
            let p = fract(t * (0.45 + 0.5 * hash(i, 1)) * 1.1 + hash(i, 2))
            let x = 0.2 + p * 2
            let y = (hash(i, 3) - 0.5) * 0.58 * (1 - 0.25 * p)
            let f = (1 - p) * min(1, p * 6) * e
            c.begin()
            c.move(x, y)
            c.line(x + 0.09 * speed, y + 0.01)
            let grain = hash(i, 4) > 0.5 ? c.ink(Tone(235, 255, 255), white) : c.ink(Tone(150, 235, 255), Tone(18, 120, 196))
            c.stroke(grain.a(f), max(0.026 * (1.2 - p), c.px), round: true)
        }
        // Bow shock.
        for n in 0..<3 {
            let i = Double(n)
            let r = 0.47 + i * 0.1 + 0.025 * sin(t * 6 + i)
            let s = 1.15 - i * 0.18
            c.begin()
            c.arc(0.04, 0, r, r, Double.pi - s, Double.pi + s)
            let tone = n > 0 ? c.ink(Tone(110, 215, 255), Tone(66, 176, 232)) : c.ink(Tone(225, 255, 255), Tone(26, 140, 208))
            c.stroke(tone.a((0.75 - i * 0.24) * (0.75 + 0.25 * surge)), max(0.04 - i * 0.01, c.px * 0.8), round: true)
        }
        c.over()
        c.begin()
        c.circle(0, 0, 0.37)
        c.fill(c.radial(-0.12, -0.06, 0.02, 0.42, [(0, hex(0xFFFFFF)), (0.4, hex(0xD3FBFF)), (0.72, hex(0x5FD0EE)), (1, hex(0x1D6FBF))]))
        c.save()
        c.clip()
        c.rotate(t * 1.3)
        for n in 0..<5 {
            let i = Double(n)
            let b = i * 1.32
            let r = 0.11 + 0.24 * hash(i, 8)
            c.begin()
            c.arc(0, 0, r, r, b, b + 0.7 + 0.9 * hash(i, 9))
            if n % 2 == 1 { c.stroke(Tone(16, 92, 170).a(0.5), 0.05, round: true) } else { c.stroke(white.a(0.8), 0.026, round: true) }
        }
        c.restore()
        c.add()
        c.dot(-0.2, 0, 0.5, c.ink(Tone(190, 250, 255), white), (0.22 + 0.4 * surge) * c.ink(1, 0.6))
        c.over()
        c.restore()
    }

    /// One ribbon of the comet's tail. Its edges stay inside the ball's own width (0.37) and narrow from there.
    private static func tail(_ c: Pen, _ t: Double, _ len: Double, dy: Double, w: Double, bend: Double, speed: Double, k: Double, _ stops: [Stop]) {
        func hold(_ y: Double, _ u: Double) -> Double {
            let l = 0.345 * (1 - 0.28 * u)
            return l * tanh(y / l)
        }
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for i in 0...14 {
            let u = Double(i) / 14
            let wave: Double = sin(u * 7 - t * speed + k) * 0.075 * u
            let cy = dy * (0.25 + u) + bend * u * u + wave
            let half = w * (1 - u * 0.96) * (0.9 + 0.25 * sin(u * 12 - t * speed * 1.6 + k))
            top.append(CGPoint(x: u * len, y: hold(cy - half, u)))
            bottom.append(CGPoint(x: u * len, y: hold(cy + half, u)))
        }
        c.begin()
        c.smooth(top)
        c.smooth(bottom.reversed(), start: false)
        c.close()
        c.fill(c.linear(0, 0, len, 0, stops))
    }

    // MARK: 30 days. A butterfly nebula: gas pours out of a dying star and new stars light up in it.

    private static func wing(_ s: Double, _ q: Double, _ r: Double, _ t: Double) -> CGPoint {
        let flare = 0.07 + 1.02 * pow(r, 0.9) * (1 - 0.3 * r * r)
        let sway = 0.05 * sin(r * 6 - t * 1.5 + q * 4 + s)
        return CGPoint(x: s * r * 1.32 * (1 - 0.16 * q * q * r), y: (q * flare + sway * r) * 0.98)
    }

    private static func nebula(_ c: Pen, _ t: Double, _ a: Double) {
        let e = out((a - 0.15) / 1.5)
        let lo = c.small
        c.save()
        c.rotate(-0.5 + 0.05 * sin(t * 0.4))
        c.scale(1 + 0.035 * sin(t * 0.9))
        c.add()
        c.dot(0, 0, 1.5, c.ink(Tone(150, 60, 220), Tone(214, 110, 232)), 0.3 * e)
        let tones = c.ink([Tone(110, 190, 255), Tone(128, 110, 255), Tone(205, 80, 235), Tone(255, 84, 160), Tone(255, 120, 120)],
                          [Tone(74, 140, 255), Tone(112, 84, 246), Tone(196, 60, 224), Tone(244, 62, 150), Tone(255, 112, 130)])
        for n in 0..<(lo ? 26 : 60) {
            let i = Double(n)
            let p = fract(t * (0.05 + 0.04 * hash(i, 1)) + hash(i, 2))
            let q = (hash(i, 3) - 0.5) * 1.8
            let at = wing(n % 2 == 1 ? 1 : -1, q, p * e, t)
            let k = min(4, Int(p * 3.6 + abs(q) * 1.4))
            c.dot(at.x, at.y, 0.16 + 0.3 * p, tones[k], c.ink(0.55, 0.62) * min(1, p * 5) * ease(1, 0.6, p))
        }
        let lines = lo ? 7 : 17
        for s in [-1.0, 1.0] {
            let night: [Stop] = [(0, Tone(235, 245, 255).a(0.95)), (0.22, Tone(140, 200, 255).a(0.7)), (0.55, Tone(214, 110, 255).a(0.62)), (0.84, Tone(255, 90, 165).a(0.5)), (1, Tone(255, 90, 140).a(0))]
            let day: [Stop] = [(0, Tone(70, 96, 230).a(0.95)), (0.22, Tone(96, 70, 228).a(0.85)), (0.55, Tone(168, 38, 206).a(0.8)), (0.84, Tone(222, 34, 126).a(0.7)), (1, Tone(255, 90, 140).a(0))]
            let gas = c.radial(0, 0, 0.05, 1.4 * max(0.1, e), c.ink(night, day))
            for n in 0..<lines {
                let i = Double(n)
                let q = mix(-1, 1, i / Double(lines - 1))
                let edge = abs(q) > 0.9
                var p: [CGPoint] = []
                for k in 0...9 {
                    let drift = 0.05 * sin(Double(k) * 0.9 + i * 2 - t * 1.2)
                    p.append(wing(s, q + drift, Double(k) / 9 * e, t))
                }
                c.begin()
                c.smooth(p)
                c.alpha(edge ? 1 : 0.22 + 0.4 * noise(t * 0.8 + i * 1.7, s + 3))
                c.stroke(gas, max(edge ? 0.045 : 0.022, c.px), round: true)
            }
            c.alpha(1)
            // Bright knots flowing down the streams.
            for n in 0..<(lo ? 5 : 16) {
                let i = Double(n)
                let p = fract(t * (0.12 + 0.1 * hash(i, 5)) + hash(i, 6))
                let at = wing(s, (hash(i, 7) - 0.5) * 1.9, p * e, t)
                c.dot(at.x, at.y, max(0.055, c.px * 2), c.ink(Tone(255, 235, 250), white), 1.1 * min(1, p * 6) * (1 - p))
            }
        }
        // Star births.
        for n in 0..<(lo ? 3 : 7) {
            let i = Double(n)
            let q = t / (2.6 + hash(i, 1) * 2) + hash(i, 2)
            let p = fract(q)
            let id = i + floor(q) * 11
            let at = wing(n % 2 == 1 ? 1 : -1, (hash(id, 3) - 0.5) * 1.5, 0.35 + 0.5 * hash(id, 4), t)
            let f = ease(0, 0.12, p) * ease(1, 0.45, p) * e
            let r = (0.07 + 0.09 * hash(id, 5)) * (0.5 + f * 0.5) * (lo ? 1.4 : 1)
            if c.day { c.dot(at.x, at.y, 0.2, Tone(120, 30, 190), 0.8 * f) }
            c.star(at.x, at.y, r, 0.16, turn: 0.5, white.a(f))
            if !c.day { c.dot(at.x, at.y, 0.2, Tone(200, 190, 255), 0.7 * f) }
            if p < 0.5 {
                c.begin()
                c.circle(at.x, at.y, p * 0.5)
                c.stroke(c.ink(Tone(220, 210, 255), Tone(150, 60, 210)).a((0.5 - p) * 1.3 * e), max(0.012, c.px * 0.7))
            }
        }
        c.over()
        // The dust ring round its waist.
        c.begin()
        c.ellipse(0, 0, 0.12, 0.35 * e)
        c.stroke(Tone(40, 12, 44).a(0.8), 0.085)
        c.add()
        c.begin()
        c.ellipse(0, 0, 0.155, 0.39 * e)
        c.stroke(c.ink(Tone(255, 176, 130).a(0.85), Tone(255, 150, 70).a(0.95)), max(0.022, c.px))
        for n in 0..<6 {
            let b = t * 1.6 + Double(n) * tau / 6
            c.dot(cos(b) * 0.155, sin(b) * 0.39 * e, 0.07, Tone(255, 214, 170), 0.55 + 0.4 * cos(b))
        }
        c.rotate(0.5)
        let pulse = 0.85 + 0.15 * sin(t * 3.4) + (1 - ease(0.1, 0.9, a)) * 1.4
        c.dot(0, 0, 0.55 * pulse, c.ink(Tone(170, 200, 255), Tone(86, 64, 226)), c.ink(0.7, 0.9))
        c.star(0, 0, 0.42 * pulse, 0.05, white.a(1))
        c.star(0, 0, 0.17 * pulse, 0.08, turn: Double.pi / 4, white.a(1))
        c.dot(0, 0, 0.2, white, 1)
        c.over()
        c.restore()
    }

    // MARK: 60 days. A crown of northern lights over a small night planet.

    /// One soft ray of light, bright at its foot. Made once and drawn many times.
    private static func curtain(_ stops: [Stop]) -> Image {
        let size = CGSize(width: 16, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            let colors = stops.map { UIColor($0.1).cgColor } as CFArray
            if let up = CGGradient(colorsSpace: space, colors: colors, locations: stops.map { CGFloat($0.0) }) {
                cg.drawLinearGradient(up, start: CGPoint(x: 0, y: 128), end: .zero, options: [])
            }
            cg.setBlendMode(.destinationIn)
            let edges = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray
            if let across = CGGradient(colorsSpace: space, colors: edges, locations: [0, 0.5, 1]) {
                cg.drawLinearGradient(across, start: .zero, end: CGPoint(x: 16, y: 0), options: [])
            }
        }
        return Image(uiImage: picture)
    }
    private static let green = curtain([
        (0, Tone(120, 255, 180).a(0)), (0.05, Tone(130, 255, 185).a(0.6)), (0.2, Tone(30, 232, 130).a(0.5)),
        (0.5, Tone(16, 170, 150).a(0.34)), (0.78, Tone(90, 70, 230).a(0.24)), (1, Tone(150, 70, 240).a(0)),
    ])
    private static let violet = curtain([
        (0, Tone(200, 120, 255).a(0)), (0.06, Tone(190, 110, 255).a(0.42)), (0.25, Tone(160, 60, 245).a(0.42)),
        (0.6, Tone(240, 60, 170).a(0.28)), (1, Tone(255, 80, 160).a(0)),
    ])

    private static let greenDay = curtain([
        (0, Tone(0, 196, 112).a(0)), (0.05, Tone(0, 190, 108).a(0.9)), (0.22, Tone(0, 204, 124).a(0.8)),
        (0.48, Tone(0, 184, 190).a(0.55)), (0.76, Tone(70, 110, 250).a(0.36)), (1, Tone(120, 70, 250).a(0)),
    ])
    private static let violetDay = curtain([
        (0, Tone(0, 170, 190).a(0)), (0.08, Tone(0, 176, 196).a(0.5)), (0.3, Tone(40, 130, 244).a(0.5)),
        (0.62, Tone(126, 70, 246).a(0.46)), (1, Tone(190, 60, 230).a(0)),
    ])

    private static func aurora(_ c: Pen, _ t: Double, _ a: Double) {
        let e = out(a / 0.7)
        let lo = c.small
        let few = [(-1.2, -0.5, 0.12), (1.2, -0.75, 0.13)]
        let many = [(-1.26, -0.5, 0.1), (1.24, -0.8, 0.12), (-1.05, -1.16, 0.08), (1.32, 0.1, 0.07), (-1.36, 0.34, 0.07)]
        c.twinkles(t, lo ? few : many, c.ink(Tone(210, 255, 240), Tone(30, 170, 130)), e)
        c.save()
        c.rotate(-0.13 + 0.04 * sin(t * 0.5))
        let py = 0.72
        let r = 0.68 * back(a / 0.6)
        c.add()
        c.dot(0, 0.1, 1.5, c.ink(Tone(40, 220, 160), Tone(70, 214, 160)), 0.3 * e)
        c.dot(0, -0.5, 1.2, c.ink(Tone(130, 70, 240), Tone(160, 130, 250)), c.ink(0.26, 0.2) * e)
        let inner = c.resolve(c.day ? greenDay : green), outer = c.resolve(c.day ? violetDay : violet)
        crown(c, t, a, outer, front: false, rx: 0.66, ry: 0.2, y0: 0.34, height: 1.25, k: 2, width: 0.12)
        crown(c, t, a, inner, front: false, rx: 0.5, ry: 0.14, y0: 0.3, height: 1.45, k: 1, width: 0.1)
        c.over()
        if r > 0.01 {
            c.begin()
            c.circle(0, py, r)
            let ground: [UInt32] = c.ink([0x2F8F86, 0x14504F, 0x0A2A38, 0x071526], [0x6FE0C0, 0x22A58E, 0x0F6F78, 0x0B4A62])
            c.fill(c.radial(-0.12, py - r * 0.75, 0.05, r * 1.7, [(0, hex(ground[0])), (0.35, hex(ground[1])), (0.75, hex(ground[2])), (1, hex(ground[3]))]))
            c.save()
            c.clip()
            for n in 0..<6 { // Continents turning past.
                let i = Double(n)
                let u = fract(i / 6 + t * 0.03)
                let squash = sin(u * Double.pi)
                let x = -cos(u * Double.pi) * r
                let y = py + (hash(i, 2) - 0.4) * r * 1.1
                let land = c.ink(Tone(120, 240, 200), Tone(214, 255, 226)).a(c.ink(0.16, 0.34) * squash)
                c.begin()
                c.ellipse(x, y, 0.2 * squash * (0.6 + hash(i, 3)), 0.09 + 0.08 * hash(i, 4), turn: 0.3)
                c.fill(land)
                c.begin()
                c.ellipse(x + 0.1 * squash, y + 0.15 * r * 1.1, 0.12 * squash, 0.06, turn: -0.5)
                c.fill(land)
            }
            c.restore()
            c.add()
            c.begin()
            c.circle(0, py, r)
            c.stroke(c.linear(0, py - r, 0, py + r * 0.7, [(0, Tone(170, 255, 225).a(0.95)), (0.5, Tone(70, 210, 190).a(0.4)), (1, Tone(60, 120, 220).a(0))]), max(0.03, c.px))
            c.dot(0, py - r * 0.72, 0.6, Tone(60, 240, 150), 0.22 * e)
        }
        c.add()
        crown(c, t, a, outer, front: true, rx: 0.66, ry: 0.2, y0: 0.34, height: 1.25, k: 2, width: 0.12)
        crown(c, t, a, inner, front: true, rx: 0.5, ry: 0.14, y0: 0.3, height: 1.45, k: 1, width: 0.1)
        c.over()
        c.restore()
    }

    /// Half of a ring of rays standing on the planet.
    private static func crown(_ c: Pen, _ t: Double, _ a: Double, _ image: GraphicsContext.ResolvedImage, front: Bool,
                              rx: Double, ry: Double, y0: Double, height: Double, k: Double, width: Double) {
        guard a > 0.45 else { return }
        let n = c.small ? 34 : 84
        for i in 0..<n {
            let turn = Double(i) / Double(n)
            let b = turn * tau
            let s = sin(b), co = cos(b)
            if (s >= 0) != front { continue }
            let grow = back((a - 0.45 - 0.7 * fract(turn + 0.25)) / 0.8)
            if grow <= 0 { continue }
            let wide: Double = 0.13 * sin(b * 3 + t * 0.9 + k)
            let fine: Double = 0.07 * sin(b * 7 - t * 1.6 + k)
            let fold = 1 + wide + fine
            let beam = noise(b * 3.5 + t * 0.9 + k * 7, k)
            let quick = noise(b * 9 - t * 2.4, k + 5)
            let h = height * (0.42 + 0.75 * beam) * grow * (front ? 0.86 : 1)
            let light = (0.25 + 0.75 * quick) * (front ? 0.85 : 0.7) * min(1, 0.35 + beam)
            let lean = co * 0.3 * h + sin(t * 0.8 + b * 2) * 0.05
            c.ray(image, x: co * rx * fold, y: y0 + s * ry * fold, width: width * (c.small ? 2.3 : 1), height: h, lean: lean, alpha: light)
        }
    }

    // MARK: 100 days. It swallows its own light, then detonates. Again and again.

    private static func supernova(_ c: Pen, _ t: Double, _ a: Double) {
        let round = 5.0, blast = 0.85
        let lo = c.small
        let first = a < round
        let q = fract(a / round) * round
        let boom = q - blast
        let p = clamp(boom / (round - blast))
        let hit = boom > 0 ? pow(1 - clamp(boom / 0.55), 2) : 0
        let charge = boom < 0 ? ease(0, blast, q) : 0
        let started = !first || boom > 0
        let cycle = floor(a / round).truncatingRemainder(dividingBy: 40)
        let fade = boom > 0 ? ease(1, 0.55, p) : 0
        c.save()
        if hit > 0 { c.translate(sin(t * 71) * 0.05 * hit, cos(t * 83) * 0.05 * hit) }
        c.add()
        c.dot(0, 0, 1.5, c.ink(Tone(255, 120, 40), Tone(255, 170, 60)), (started ? 0.38 : 0.1) * (1 - 0.65 * charge) + hit * c.ink(0.7, 0.4))
        c.dot(0, 0, 1.55, c.ink(Tone(255, 60, 140), Tone(255, 110, 150)), 0.2 * fade)
        // Rays.
        let rays = lo ? 12 : 22
        let ray: [Stop] = c.ink([(0, Tone(255, 250, 225).a(0.95)), (0.4, Tone(255, 190, 80).a(0.6)), (1, Tone(255, 90, 60).a(0))],
                                [(0, Tone(255, 214, 90).a(1)), (0.4, Tone(255, 160, 30).a(0.9)), (1, Tone(240, 80, 30).a(0))])
        let reach = (1 - 0.72 * charge) * (started ? 1 : charge * 0.5)
        for n in 0..<rays {
            let i = Double(n)
            let odd = n % 2 == 1
            let b = i / Double(rays) * tau + t * 0.1 + hash(i, 1) * 0.2
            let flicker = 0.75 + 0.35 * noise(t * 2.6 + i * 5, 2)
            let l = (odd ? 0.72 : 1.12) * flicker * reach * (1 + 0.35 * hit)
            let w = odd ? 0.045 : 0.075
            let dx = cos(b), dy = sin(b)
            c.begin()
            c.move(-dy * w, dx * w)
            c.line(dx * l, dy * l)
            c.line(dy * w, -dx * w)
            c.close()
            c.fill(c.linear(0, 0, dx * l, dy * l, ray))
        }
        // Light falling in before the blast.
        if charge > 0 {
            for n in 0..<(lo ? 10 : 26) {
                let i = Double(n)
                let b = hash(i, 4) * tau
                let k = fract(hash(i, 5) + q * 1.5)
                let r = mix(1.4, 0.12, k * k)
                let l = 0.05 + 0.25 * k
                c.begin()
                c.move(cos(b) * r, sin(b) * r)
                c.line(cos(b) * (r + l), sin(b) * (r + l))
                c.stroke(c.ink(Tone(170, 210, 255), Tone(46, 116, 226)).a(k * charge), max(0.018, c.px))
            }
        }
        if boom > 0 { shell(c, t, p: p, cycle: cycle, fade: fade) }
        let waiting = mix(started ? 0.34 : 0.05, 0.13, charge) + 0.03 * sin(t * 30) * charge
        let core = boom < 0 ? waiting : 0.2 + 0.22 * hit + 0.02 * sin(t * 4)
        let halo = boom < 0 ? c.ink(Tone(170, 205, 255), Tone(255, 120, 30)) : c.ink(Tone(255, 190, 90), Tone(255, 150, 20))
        c.dot(0, 0, core * 3.1, halo, 0.95)
        c.dot(0, 0, core * 1.7, white, 1)
        c.dot(0, 0, core * 1.1, white, 1)
        c.star(0, 0, core * (3.3 + hit * 0.8), 0.035, white.a(0.9))
        c.star(0, 0, core * 1.7, 0.05, turn: Double.pi / 4, white.a(0.9))
        if hit > 0 { c.dot(0, 0, 1.55, c.ink(Tone(255, 250, 235), Tone(255, 226, 120)), hit * c.ink(1.2, 0.9)) }
        c.over()
        c.restore()
    }

    /// The blast: glowing gas, thin filaments and fingers of light, with a blue shock front ahead of it.
    private static func shell(_ c: Pen, _ t: Double, p: Double, cycle: Double, fade: Double) {
        let lo = c.small
        let r = 0.22 + out(pow(p, 0.62)) * 0.94
        func edge(_ b: Double, _ k: Double) -> Double {
            let two: Double = sin(b * 2 + cycle * 1.7) * 0.28
            let three: Double = sin(b * 3 - 1.1 + cycle * 2.3 + k * 0.4) * 0.34
            let five: Double = sin(b * 5 + 0.6 + cycle) * 0.3
            let fine: Double = 0.028 * sin(b * 11 + k * 2 + cycle) * p
            return 1 + 0.2 * (0.35 + p) * (two + three + five) + fine
        }
        let gas = lo ? 14 : 30
        let warm = [Tone(255, 70, 70), c.ink(Tone(255, 130, 40), Tone(255, 140, 30)), Tone(255, 60, 140)]
        for n in 0..<gas {
            let i = Double(n)
            let b = i / Double(gas) * tau + hash(i, 3) * 0.2
            let d = r * 0.88 * edge(b, 1)
            c.dot(cos(b) * d, sin(b) * d, 0.16 + 0.26 * p, warm[n % 3], fade * (0.35 + 0.4 * noise(i * 0.9 + t, 8)))
        }
        let fingers = lo ? 22 : 54
        for n in 0..<fingers {
            let i = Double(n)
            let b = i / Double(fingers) * tau + hash(i, 6) * 0.1
            let d = r * edge(b, 1)
            let l = r * (0.1 + 0.34 * hash(i + cycle, 7))
            let w = (0.012 + 0.018 * hash(i, 8)) / d
            let waist = d - l * 0.3
            c.begin()
            c.move(cos(b) * d * 1.03, sin(b) * d * 1.03)
            c.line(cos(b + w) * waist, sin(b + w) * waist)
            c.line(cos(b) * (d - l), sin(b) * (d - l))
            c.line(cos(b - w) * waist, sin(b - w) * waist)
            c.close()
            let finger = n % 3 > 0 ? c.ink(Tone(255, 176, 84), Tone(240, 96, 24)) : c.ink(Tone(255, 226, 170), Tone(255, 190, 60))
            c.fill(finger.a(fade * c.ink(0.75, 0.85)))
        }
        let threads = c.ink([Tone(255, 96, 84), Tone(255, 190, 96), Tone(255, 240, 200)], [Tone(230, 50, 60), Tone(248, 130, 20), Tone(255, 186, 50)])
        let filaments: [(Double, Tone, Double, Double)] = [(0.93, threads[0], 0.05, 1), (1, threads[1], 0.032, 1), (1.05, threads[2], 0.018, 2)]
        for (m, tone, w, k) in filaments {
            c.begin()
            for i in 0..<90 {
                let b = Double(i) / 90 * tau
                let d = r * m * edge(b, k)
                if i == 0 { c.move(cos(b) * d, sin(b) * d) } else { c.line(cos(b) * d, sin(b) * d) }
            }
            c.close()
            c.stroke(tone.a(fade * 0.8), max(w * (1.2 - 0.6 * p), c.px))
        }
        let front = 0.3 + out(pow(p, 0.5)) * 1.16
        c.begin()
        c.circle(0, 0, front)
        c.stroke(c.ink(Tone(110, 190, 255), Tone(50, 140, 246)).a(0.9 * ease(0.62, 0.1, p)), max(0.05 * (1 - p), c.px))
        c.begin()
        c.ellipse(0, 0, min(1.5, front * 1.05), front * 0.28, turn: -0.38)
        c.stroke(c.ink(Tone(255, 246, 220), Tone(250, 150, 30)).a(ease(0.9, 0.15, p)), max(0.045 * (1 - p * 0.7), c.px))
        let debris = c.ink([Tone(255, 226, 150), Tone(255, 130, 90), Tone(190, 220, 255)], [Tone(246, 150, 20), Tone(232, 70, 40), Tone(60, 130, 236)])
        for n in 0..<(lo ? 14 : 40) {
            let id = Double(n) + cycle * 53
            let b = hash(id, 1) * tau
            let speed = 0.55 + 0.85 * hash(id, 2)
            let d = 0.15 + out(pow(p, 0.7)) * speed * 1.05
            let l = 0.26 * (1 - p) * speed
            let f = ease(1, 0.5, p)
            c.begin()
            c.move(cos(b) * d, sin(b) * d)
            c.line(cos(b) * (d - l), sin(b) * (d - l))
            c.stroke(debris[n % 3].a(f * 0.8), max(0.022, c.px))
            c.dot(cos(b) * d, sin(b) * d, max(0.06, c.px * 2), c.ink(Tone(255, 240, 205), Tone(240, 100, 20)), f)
        }
    }

    // MARK: 365 days. Orbit's own planet and one bright ring, set with a light for each of the seven milestones before it.

    private static let lights = [Tone(255, 255, 255), Tone(255, 112, 52), Tone(96, 140, 255), Tone(84, 226, 255), Tone(255, 96, 204), Tone(72, 240, 156), Tone(255, 196, 72)]
    private static let dayLights = [Tone(255, 255, 255), Tone(250, 86, 30), Tone(60, 108, 240), Tone(20, 180, 226), Tone(236, 56, 176), Tone(16, 190, 110), Tone(250, 170, 20)]
    private static let tilt = -0.34, flat = 0.27, ringEdge = 1.4, ringMiddle = 1.2

    private static func fullOrbit(_ c: Pen, _ t: Double, _ a: Double) {
        let e = back(a / 0.8)
        let drawn = ease(0.45, 1.7, a) * tau
        c.add()
        let aura = (0.55 + 0.08 * sin(t * 1.1)) * min(1, e) * c.ink(1, 0.8)
        c.dot(0, 0, 1.5, c.ink(Tone(112, 86, 245), Tone(150, 128, 250)), aura)
        if !c.day { c.dot(0, 0, 1.1, Tone(170, 140, 255), 0.3 * min(1, e)) }
        c.over()
        c.save()
        c.rotate(tilt)
        // The far half of the ring goes behind the planet, the near half in front of it.
        halfRing(c, front: false, drawn: drawn)
        ringLights(c, t, a, front: false)
        planet(c, t, r: 0.72 * e, shadow: drawn / tau)
        halfRing(c, front: true, drawn: drawn)
        ringLights(c, t, a, front: true)
        c.restore()
        // When the seventh light is in place, one wave of light runs out.
        let w = (a - 2.7) / 1.3
        if w > 0 && w < 1 {
            c.add()
            c.dot(0, 0, 1.5, Tone(190, 170, 255), 0.5 * (1 - w))
            c.begin()
            c.circle(0, 0, mix(0.72, 1.5, out(w)))
            c.stroke(c.ink(Tone(214, 200, 255), Tone(110, 80, 236)).a(0.8 * (1 - w)), max(0.06 * (1 - w), c.px))
            c.over()
        }
    }

    private static func halfRing(_ c: Pen, front: Bool, drawn: Double) {
        guard drawn > 0 else { return }
        let from = Double.pi * 0.85
        let h0 = front ? 0 : Double.pi
        let y = ringEdge * flat
        func sheen(_ l: Double) -> GraphicsContext.Shading { // Dim far side, bright near side.
            let night: [Stop] = [(0, Tone(92, 70, 196).a(l * 0.6)), (0.5, Tone(150, 128, 246).a(l * 0.85)), (1, Tone(226, 216, 255).a(l))]
            let day: [Stop] = [(0, Tone(150, 130, 236).a(l * 0.7)), (0.5, Tone(120, 96, 232).a(l * 0.9)), (1, Tone(98, 70, 220).a(l))]
            return c.linear(0.04, -y, -0.04, y, c.ink(night, day))
        }
        // The ring draws itself on when it unlocks.
        for s0 in drawn >= tau ? [0] : [from, from + tau, from - tau] {
            let b0 = max(h0, s0), b1 = min(h0 + Double.pi + 0.004, s0 + drawn)
            if b1 <= b0 { continue }
            for (r0, r1, l) in [(1.0, 1.09, 0.6), (1.115, 1.285, 0.96), (1.31, ringEdge, 0.62)] {
                c.begin()
                c.arc(0, 0, r1, r1 * flat, b0, b1)
                c.arc(0, 0, r0, r0 * flat, b1, b0)
                c.close()
                c.fill(sheen(l))
            }
            c.begin()
            c.arc(0, 0, ringEdge, y, b0, b1)
            let rim: [Stop] = c.ink([(0, Tone(238, 232, 255).a(0.4)), (1, Tone(246, 242, 255).a(0.95))], [(0, Tone(110, 86, 220).a(0.5)), (1, Tone(60, 34, 170).a(0.9))])
            c.stroke(c.linear(0, -y, 0, y, rim), max(0.014, c.px * 0.8))
        }
    }

    private static func ringLights(_ c: Pen, _ t: Double, _ a: Double, front: Bool) {
        for (n, tone) in c.ink(lights, dayLights).enumerated() {
            let i = Double(n)
            let f = i / 7 * tau + t * 0.32
            let z = sin(f)
            if (z >= 0) != front { continue }
            let at = 1.5 + i * 0.16
            let pop = a > at ? back((a - at) / 0.4) : 0
            if pop <= 0 { continue }
            let x = cos(f) * ringMiddle, y = z * ringMiddle * flat
            let r = 0.088 * (1 + 0.22 * z) * pop * (c.small ? 1.25 : 1)
            c.add()
            c.dot(x, y, r * 2.8, c.day && n == 0 ? Tone(110, 84, 236) : tone, front ? 0.75 : 0.45)
            c.over()
            c.begin()
            c.circle(x, y, r)
            c.fill(c.radial(x - r * 0.3, y - r * 0.35, 0, r * 1.35, [(0, white.a(1)), (0.35, tone.a(1)), (1, tone.a(0.75))]))
        }
    }

    private static func planet(_ c: Pen, _ t: Double, r: Double, shadow: Double) {
        guard r > 0.01 else { return }
        c.save()
        c.begin()
        c.circle(0, 0, r)
        c.clip()
        c.begin()
        c.rect(-1, -1, 2, 2)
        c.fill(c.linear(-r * 0.4, -r, r * 0.4, r, [(0, hex(0xD9CCFF)), (0.35, hex(0xA48BFA)), (0.7, hex(0x6C4CE4)), (1, hex(0x35209A))]))
        for n in 0..<4 { // A few slow, wide bands of cloud.
            let i = Double(n)
            let y = -0.5 + i * 0.3
            var top: [CGPoint] = [], bottom: [CGPoint] = []
            for k in 0...10 {
                let x = -0.8 + Double(k) * 0.16
                let upper: Double = 0.022 * sin(x * 4 + t * (0.5 + i * 0.1) + i * 2)
                let lower: Double = 0.022 * sin(x * 4.6 + t * (0.55 + i * 0.1) + i * 2.6)
                top.append(CGPoint(x: x, y: y + upper))
                bottom.append(CGPoint(x: x, y: y + 0.1 + lower))
            }
            c.begin()
            c.smooth(top)
            c.smooth(bottom.reversed(), start: false)
            c.close()
            c.fill(n % 2 == 1 ? Tone(66, 36, 176).a(0.26) : Tone(255, 244, 255).a(0.2))
        }
        if shadow > 0 { // The ring's shadow.
            c.begin()
            c.arc(0, 0.1, ringMiddle, ringMiddle * flat, 0, Double.pi)
            c.stroke(Tone(24, 10, 84).a(0.5 * shadow), 0.17)
        }
        c.rotate(-tilt)
        c.begin()
        c.rect(-1, -1, 2, 2)
        c.fill(c.radial(-0.26, -0.3, 0.1, 1.12, [(0, white.a(0.4)), (0.4, white.a(0)), (0.62, Tone(18, 6, 70).a(0.12)), (1, Tone(12, 4, 54).a(0.88))]))
        c.restore()
        c.add()
        c.begin()
        c.circle(0, 0, r)
        c.stroke(c.linear(-r * 0.4, -r, r * 0.4, r, [(0, Tone(255, 250, 255).a(0.8)), (0.5, Tone(190, 160, 255).a(0.2)), (1, Tone(120, 90, 255).a(0))]), max(0.02, c.px))
        c.over()
    }
}

// MARK: - On screen

/// A milestone icon. `size` is the whole picture, glow included.
struct StreakIcon: View {
    /// Milestone.palette
    let icon: Int
    var size: CGFloat
    /// Locked icons are grey and stand still, so you can see the shape of what's next.
    var locked: Bool = false
    var moving: Bool = true
    /// Change this to play the unlock animation again. 0 shows the icon already unlocked.
    var play: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var born: Date?
    @State private var appeared = Date()

    var body: some View {
        let still = StreakArt.still(icon)
        let day = scheme == .light
        Group {
            if locked || !moving || reduceMotion {
                Canvas { context, box in
                    StreakArt.paint(context, box, icon: icon, t: still, a: StreakArt.settled(icon), day: day)
                }
            } else {
                TimelineView(.animation(minimumInterval: size >= 100 ? 1.0 / 60.0 : 1.0 / 30.0)) { timeline in
                    let now = timeline.date
                    // A day's worth of seconds keeps the numbers small and exact.
                    let clock = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
                    let age = born.map { now.timeIntervalSince($0) } ?? StreakArt.settled(icon) + now.timeIntervalSince(appeared)
                    Canvas { context, box in
                        StreakArt.paint(context, box, icon: icon, t: still + clock, a: age, day: day)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        // The light fades out before the edge of the picture, so nothing is ever cut off square.
        .mask(
            RadialGradient(gradient: Gradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)]),
                           center: .center, startRadius: 0, endRadius: size / 2)
        )
        .saturation(locked ? 0 : 1)
        .contrast(locked && day ? 0.55 : 1)
        .brightness(locked && day ? 0.14 : 0)
        .colorMultiply(locked && !day ? Color(white: 0.62) : .white)
        .opacity(locked ? (day ? 0.5 : 0.62) : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if play > 0 { born = Date() } }
        .onChange(of: play) { value in born = value > 0 ? Date() : nil }
    }
}
