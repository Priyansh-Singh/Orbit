import SwiftUI
import UIKit
import SpriteKit

// MARK: - Flow layout for wrapping chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 14
    var lineSpacing: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            x += size.width
            widest = max(widest, x)
            x += spacing
            lineHeight = max(lineHeight, size.height)
        }
        let width = proposal.width ?? widest
        return CGSize(width: width.isFinite ? width : widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - Confetti

struct ConfettiView: UIViewRepresentable {
    var trigger: Int

    func makeUIView(context: Context) -> ConfettiUIView {
        let view = ConfettiUIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ConfettiUIView, context: Context) {
        if context.coordinator.lastTrigger != trigger {
            context.coordinator.lastTrigger = trigger
            uiView.burst()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(initial: trigger) }

    final class Coordinator {
        var lastTrigger: Int
        init(initial: Int) { lastTrigger = initial }
    }
}

final class ConfettiUIView: UIView {
    private static let images: [UIImage] = ConfettiUIView.makeImages()
    private static let tints: [UIColor] = [
        UIColor(red: 0.62, green: 0.55, blue: 0.97, alpha: 1),
        UIColor(red: 0.47, green: 0.40, blue: 0.86, alpha: 1),
        UIColor(red: 0.78, green: 0.74, blue: 0.98, alpha: 1),
        UIColor(red: 0.36, green: 0.31, blue: 0.70, alpha: 1),
    ]

    func burst() {
        guard bounds.width > 0 else { return }
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -16)
        emitter.emitterSize = CGSize(width: bounds.width * 1.1, height: 2)
        var cells: [CAEmitterCell] = []
        for (i, image) in Self.images.enumerated() {
            for (j, tint) in Self.tints.enumerated() where (i + j) % 2 == 0 {
                let cell = CAEmitterCell()
                cell.contents = image.cgImage
                cell.color = tint.cgColor
                cell.birthRate = 9
                cell.lifetime = 5
                cell.velocity = 150
                cell.velocityRange = 90
                cell.emissionLongitude = .pi / 2
                cell.emissionRange = .pi / 3
                cell.yAcceleration = 230
                cell.spin = 2.5
                cell.spinRange = 5
                cell.scale = 0.6
                cell.scaleRange = 0.3
                cell.alphaSpeed = -0.12
                cells.append(cell)
            }
        }
        emitter.emitterCells = cells
        emitter.beginTime = CACurrentMediaTime()
        layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { emitter.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { emitter.removeFromSuperlayer() }
    }

    private static func makeImages() -> [UIImage] {
        let size = CGSize(width: 22, height: 22)
        let renderer = UIGraphicsImageRenderer(size: size)
        let dot = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 5, y: 5, width: 12, height: 12))
        }
        let crescent = renderer.image { _ in
            let path = UIBezierPath(arcCenter: CGPoint(x: 11, y: 11), radius: 7, startAngle: .pi * 0.15, endAngle: .pi * 1.1, clockwise: true)
            path.lineWidth = 3.2
            path.lineCapStyle = .round
            UIColor.white.setStroke()
            path.stroke()
        }
        let squiggle = renderer.image { _ in
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 4, y: 15))
            path.addCurve(to: CGPoint(x: 18, y: 7), controlPoint1: CGPoint(x: 8, y: 3), controlPoint2: CGPoint(x: 13, y: 20))
            path.lineWidth = 3
            path.lineCapStyle = .round
            UIColor.white.setStroke()
            path.stroke()
        }
        let petal = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 3, y: 7, width: 16, height: 8))
        }
        return [dot, crescent, squiggle, petal]
    }
}

// MARK: - Slide to confirm

struct SlideToConfirm: View {
    let title: String
    var onComplete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var done = false
    private let knob: CGFloat = 60

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(hex: 0x40366A))
                    .frame(height: knob - 6)
                    .padding(.leading, 4)
                    .opacity(done ? 0 : 1)
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0x9384E0))
                    .modifier(Shimmer(active: !done))
                    .frame(maxWidth: .infinity)
                    .padding(.leading, knob)
                    .opacity(done ? 0 : Double(1 - min(1, offset / max(1, geo.size.width - knob))))
                knobView
                    .offset(x: offset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                guard !done else { return }
                                offset = min(max(0, value.translation.width), geo.size.width - knob)
                            }
                            .onEnded { _ in
                                guard !done else { return }
                                let maxX = geo.size.width - knob
                                if offset > maxX * 0.75 {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                        offset = maxX
                                        done = true
                                    }
                                    Haptics.success()
                                    onComplete()
                                } else {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { offset = 0 }
                                }
                            }
                    )
            }
        }
        .frame(height: knob)
    }

    private var knobView: some View {
        ZStack {
            Circle().fill(Color.black)
            Circle().stroke(Color(hex: 0x7E6CD9), lineWidth: 5)
            Image(systemName: "chevron.right")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white)
        }
        .frame(width: knob, height: knob)
    }
}

// MARK: - Falling emoji pile (onboarding celebration)

final class PileScene: SKScene {
    private var pending: [(String, UIColor)] = []
    private var started = false

    static func make(size: CGSize, items: [(String, UIColor)]) -> PileScene {
        let scene = PileScene(size: size)
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear
        scene.pending = items
        return scene
    }

    override func didMove(to view: SKView) {
        view.allowsTransparency = true
        backgroundColor = .clear
        guard !started else { return }
        started = true
        physicsWorld.gravity = CGVector(dx: 0, dy: -7.5)
        let walls = SKPhysicsBody(edgeLoopFrom: CGRect(x: 0, y: 0, width: size.width, height: size.height * 4))
        walls.friction = 0.5
        physicsBody = walls
        drop()
    }

    private func drop() {
        let radius = max(22, min(30, size.width / 13.5))
        var delay: TimeInterval = 0.2
        for (emoji, color) in pending.shuffled() {
            let image = PileScene.ball(emoji: emoji, color: color, radius: radius)
            let node = SKSpriteNode(texture: SKTexture(image: image), size: CGSize(width: radius * 2, height: radius * 2))
            let lo = radius
            let hi = max(radius + 1, size.width - radius)
            node.position = CGPoint(x: CGFloat.random(in: lo...hi), y: size.height + radius + CGFloat.random(in: 0...80))
            node.zRotation = CGFloat.random(in: -0.5...0.5)
            let body = SKPhysicsBody(circleOfRadius: radius * 0.97)
            body.restitution = 0.3
            body.friction = 0.4
            body.angularDamping = 0.7
            body.linearDamping = 0.1
            node.physicsBody = body
            run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.run { [weak self] in self?.addChild(node) },
            ]))
            delay += 0.08
        }
    }

    static func ball(emoji: String, color: UIColor, radius: CGFloat) -> UIImage {
        let size = CGSize(width: radius * 2, height: radius * 2)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            color.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
            let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: radius * 1.05)])
            let bounds = text.size()
            text.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2))
        }
    }
}

/// A soft band of light that sweeps across text, hinting that it can be slid.
struct Shimmer: ViewModifier {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if active && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let phase = CGFloat((timeline.date.timeIntervalSinceReferenceDate / 2.6).truncatingRemainder(dividingBy: 1))
                let center = phase * 1.6 - 0.3
                content.overlay(
                    LinearGradient(stops: [
                        Gradient.Stop(color: Color.white.opacity(0), location: Shimmer.clamp(center - 0.15)),
                        Gradient.Stop(color: Color.white.opacity(0.75), location: Shimmer.clamp(center)),
                        Gradient.Stop(color: Color.white.opacity(0), location: Shimmer.clamp(center + 0.15)),
                    ], startPoint: .leading, endPoint: .trailing)
                    .mask(content)
                )
            }
        } else {
            content
        }
    }

    static func clamp(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }
}
