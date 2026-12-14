import SwiftUI

struct FocusView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var focus: FocusTimer
    @EnvironmentObject var noise: NoisePlayer

    @State private var confetti = 0

    var body: some View {
        ZStack(alignment: .top) {
            ScreenBackground(top: Theme.purpleTop, reach: 0.5)
            VStack(spacing: 0) {
                topButtons
                    .padding(.horizontal, 16)
                titleBlock
                    .padding(.top, 49)
                FocusDial(fraction: focus.dialFraction,
                          centerValue: centerValue,
                          centerLabel: centerLabel,
                          interactive: focus.phase == .idle,
                          running: focus.phase == .running,
                          minutes: $focus.minutes)
                    .frame(width: 242, height: 242)
                    .padding(.top, 45)
                controls
                    .padding(.top, 20)
                Text(todayLine)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.tertiaryText)
                    .padding(.top, 16)
                Spacer(minLength: 100)
            }
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onChange(of: focus.finishCount) { _ in confetti += 1 }
        .onAppear {
            if Demo.name == "focus-running" && focus.phase == .idle,
               let task = store.tasks(on: Date()).first(where: { store.status(of: $0, on: Date()) == nil && $0.minutes >= 20 }) {
                focus.attach(task)
                focus.minutes = 25
                focus.start()
            }
        }
    }

    // MARK: Top

    private var topButtons: some View {
        HStack {
            Menu {
                ForEach(NoisePlayer.Kind.allCases) { kind in
                    Button {
                        Haptics.selection()
                        noise.play(kind)
                    } label: {
                        if noise.kind == kind {
                            Label("\(kind.title) · \(kind.subtitle)", systemImage: "checkmark")
                        } else {
                            Text("\(kind.title) · \(kind.subtitle)")
                        }
                    }
                }
            } label: {
                TopCapsule(icon: "music.note", title: noise.kind == .off ? "Tune in" : noise.kind.title, active: noise.kind != .off)
            }
            Spacer()
            Menu {
                let tasks = store.tasks(on: Date()).filter { store.status(of: $0, on: Date()) == nil }.sorted(by: PlanTask.ordering)
                if tasks.isEmpty {
                    Text("No open tasks today")
                }
                ForEach(tasks) { task in
                    Button("\(task.emoji) \(task.title)") {
                        Haptics.selection()
                        focus.attach(task)
                    }
                }
                if focus.taskId != nil {
                    Divider()
                    Button("Just focus, no task") { focus.detach() }
                }
            } label: {
                TopCapsule(icon: "timer", title: focus.taskId == nil ? "Pick a task" : "Change task", active: focus.taskId != nil)
            }
            .disabled(focus.phase == .running || focus.phase == .paused)
        }
    }

    private var titleBlock: some View {
        VStack(spacing: 6) {
            if focus.taskId != nil {
                Text(focus.emoji)
                    .font(.system(size: 24))
                Text(focus.label)
                    .font(AppFont.display(28))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 30)
            } else {
                Text(focus.phase == .finished ? "Nice focus ✨" : "Focus")
                    .font(AppFont.display(36))
                    .foregroundColor(.white)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: focus.taskId)
    }

    // MARK: Dial text

    private var centerValue: String {
        switch focus.phase {
        case .idle:
            return "\(focus.minutes)"
        case .finished:
            return "0"
        case .running, .paused:
            let left = Int(focus.remaining().rounded(.up))
            if left >= 60 { return "\(Int((Double(left) / 60).rounded(.up)))" }
            return "\(left)"
        }
    }

    private var centerLabel: String {
        switch focus.phase {
        case .idle: return "MINS"
        case .finished: return "DONE"
        case .paused: return "PAUSED"
        case .running: return focus.remaining() >= 60 ? "MINS LEFT" : "SECONDS"
        }
    }

    private var todayLine: String {
        let m = store.focusMinutes(on: Date())
        if m == 0 { return "Drag the ring to set your time" }
        return "\(Day.duration(m)) focused today"
    }

    // MARK: Controls

    @ViewBuilder private var controls: some View {
        switch focus.phase {
        case .idle:
            FocusButton(title: "Start", icon: "play.fill") {
                Haptics.medium()
                focus.start()
            }
        case .running:
            HStack(spacing: 12) {
                SmallRoundButton(icon: "stop.fill") { stopEarly() }
                FocusButton(title: "Pause", icon: "pause.fill") {
                    Haptics.light()
                    focus.pause()
                }
                SmallRoundButton(icon: "goforward.plus") {
                    Haptics.light()
                    focus.addFiveMinutes()
                }
            }
        case .paused:
            HStack(spacing: 12) {
                SmallRoundButton(icon: "stop.fill") { stopEarly() }
                FocusButton(title: "Resume", icon: "play.fill") {
                    Haptics.light()
                    focus.resume()
                }
                SmallRoundButton(icon: "goforward.plus") {
                    Haptics.light()
                    focus.addFiveMinutes()
                }
            }
        case .finished:
            VStack(spacing: 12) {
                if let id = focus.taskId, let task = store.task(withId: id), store.status(of: task, on: Date()) != .done {
                    FocusButton(title: "Mark \"\(task.title)\" done", icon: "checkmark") {
                        if store.toggleDone(task, on: Date()) {
                            Haptics.success()
                            confetti += 1
                        }
                        focus.reset()
                        focus.detach()
                    }
                }
                Button {
                    Haptics.light()
                    focus.reset()
                } label: {
                    Text("Start another")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(10)
                }
            }
            .padding(.horizontal, 30)
        }
    }

    private func stopEarly() {
        Haptics.medium()
        let minutes = focus.stop()
        store.addFocus(minutes: minutes)
    }
}

// MARK: - Dial

struct FocusDial: View {
    let fraction: Double
    let centerValue: String
    let centerLabel: String
    let interactive: Bool
    var running: Bool = false
    @Binding var minutes: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring = size * 0.149
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0x3A2E5E), Color(hex: 0x2A2246)], startPoint: .top, endPoint: .bottom))
                Circle()
                    .fill(Color(hex: 0x0E0C14))
                    .padding(ring)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.002, min(1, fraction))))
                    .stroke(Theme.arc, style: StrokeStyle(lineWidth: ring * 0.9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(ring / 2)
                TickMarks(fraction: fraction, inner: 0.78, outer: 0.92)
                    .stroke(Color(hex: 0x6E5BD0).opacity(0.75), lineWidth: 1.2)
                handle(size: size, ring: ring)
                labels(size: size, ring: ring)
                VStack(spacing: 0) {
                    Text(centerValue)
                        .font(AppFont.display(size * 0.215))
                        .foregroundColor(.white)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: running))
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: centerValue)
                    Text(centerLabel)
                        .font(.system(size: size * 0.074, weight: .medium))
                        .tracking(0.6)
                        .foregroundColor(.white)
                }
            }
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(RadialGradient(gradient: Gradient(colors: [Theme.arc.opacity(0.45), Theme.arc.opacity(0)]),
                                         center: .center, startRadius: size * 0.42, endRadius: size * 0.62))
                    .frame(width: size * 1.3, height: size * 1.3)
                    .scaleEffect(breathe ? 1.04 : 0.96)
                    .opacity(running ? (breathe ? 1 : 0.55) : 0)
                    .animation(running && !reduceMotion ? .easeInOut(duration: 2.2).repeatForever(autoreverses: true) : .easeOut(duration: 0.4), value: breathe)
                    .animation(.easeInOut(duration: 0.5), value: running)
                    .allowsHitTesting(false)
            )
            .contentShape(Circle())
            .onAppear { breathe = running }
            .onChange(of: running) { on in breathe = on }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard interactive else { return }
                        update(at: value.location, size: size)
                    }
            )
            .animation(.easeOut(duration: 0.15), value: fraction)
        }
    }

    private func handle(size: CGFloat, ring: CGFloat) -> some View {
        let angle = CGFloat(min(1, max(0, fraction))) * 2 * .pi
        let radius = size / 2 - ring / 2
        return Image(systemName: "arrow.down")
            .font(.system(size: ring * 0.32, weight: .semibold))
            .foregroundColor(Color(hex: 0x5A47B8))
            .rotationEffect(.radians(Double(angle) - .pi / 2))
            .offset(x: sin(angle) * radius, y: -cos(angle) * radius)
            .opacity(interactive && fraction > 0.04 ? 1 : 0)
    }

    private func labels(size: CGFloat, ring: CGFloat) -> some View {
        let r = size / 2 - ring - size * 0.08
        return ZStack {
            dialLabel("60").offset(y: -r)
            dialLabel("15").offset(x: r)
            dialLabel("30").offset(y: r)
            dialLabel("45").offset(x: -r)
        }
        .font(.system(size: size * 0.07, weight: .medium))
    }

    private func dialLabel(_ text: String) -> some View {
        Text(text).foregroundColor(Color(hex: 0x6B6B72))
    }

    private func update(at point: CGPoint, size: CGFloat) {
        let dx = point.x - size / 2
        let dy = point.y - size / 2
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        var value = Int((angle / (2 * .pi) * 60).rounded())
        if value == 0 { value = minutes > 30 ? 60 : 1 }
        if minutes >= 50 && value <= 10 { value = 60 }
        if minutes <= 10 && value >= 50 { value = 1 }
        value = min(60, max(1, value))
        if value != minutes {
            minutes = value
            Haptics.selection()
        }
    }
}

struct TickMarks: Shape {
    var fraction: Double
    var inner: CGFloat
    var outer: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let total = Int(min(1, max(0, fraction)) * 120)
        guard total > 1 else { return path }
        for i in 1..<total {
            let a = Double(i) / 120.0 * 2 * Double.pi
            let s = CGFloat(sin(a))
            let c = CGFloat(cos(a))
            path.move(to: CGPoint(x: center.x + s * radius * inner, y: center.y - c * radius * inner))
            path.addLine(to: CGPoint(x: center.x + s * radius * outer, y: center.y - c * radius * outer))
        }
        return path
    }
}

// MARK: - Buttons

struct TopCapsule: View {
    let icon: String
    let title: String
    var active: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold))
            Text(title).font(.system(size: 17, weight: .medium)).lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.leading, 17)
        .padding(.trailing, 19)
        .frame(height: 44)
        .contentShape(Capsule())
        .liquidGlass(in: Capsule(), tint: active ? Color(hex: 0x6A57C8).opacity(0.75) : nil)
    }
}

struct FocusButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .lineLimit(1)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 30)
            .frame(height: 48)
            .background(Capsule().fill(Color(hex: 0x2F2929)))
        }
        .buttonStyle(PressableStyle())
    }
}

struct SmallRoundButton: View {
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 48, height: 48)
                .contentShape(Circle())
                .liquidGlass(in: Circle())
        }
        .buttonStyle(PressableStyle())
    }
}
