import SwiftUI

struct FocusView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var focus: FocusTimer
    @EnvironmentObject var noise: NoisePlayer

    @State private var confetti = 0

    /// Counting down (or paused), as opposed to choosing a time.
    private var inSession: Bool { focus.phase == .running || focus.phase == .paused }

    var body: some View {
        if #available(iOS 26.0, *), NativeBar.isOn {
            NavigationStack {
                page
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { buttons }
            }
        } else {
            page
        }
    }

    private var page: some View {
        ZStack(alignment: .top) {
            ScreenBackground(top: Theme.purpleTop, reach: 0.5)
            VStack(spacing: 0) {
                if !NativeBar.isOn {
                    topButtons
                        .padding(.horizontal, 16)
                }
                titleBlock
                    .padding(.top, NativeBar.isOn ? 36 : 44)
                if focus.phase == .idle {
                    FocusDial(fraction: focus.dialFraction, minutes: $focus.minutes)
                        .frame(width: 242, height: 242)
                        .padding(.top, 45)
                        .transition(.opacity)
                } else {
                    FocusRing(fraction: focus.elapsedFraction,
                              emoji: focus.taskId == nil ? "🪐" : focus.emoji,
                              color: focus.taskId == nil ? Pastel.lavender.color : Color.task(focus.color),
                              resting: focus.phase == .paused)
                        .frame(width: 242, height: 242)
                        .padding(.top, 38)
                        .transition(.opacity)
                }
                if inSession {
                    Text(clock)
                        .font(AppFont.display(44))
                        .monospacedDigit()
                        .foregroundColor(Theme.text)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: clock)
                        .padding(.top, 30)
                        .accessibilityLabel("\(clock) left")
                }
                controls
                    .padding(.top, inSession ? 16 : 20)
                if !inSession {
                    Text(todayLine)
                        .font(.ui(13, .medium))
                        .foregroundColor(Theme.tertiaryText)
                        .padding(.top, 16)
                }
                Spacer(minLength: NativeBar.isOn ? 8 : 100)
            }
            .animation(.easeInOut(duration: 0.3), value: focus.phase)
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onChange(of: focus.finishCount) { _ in confetti += 1 }
        .onAppear {
            if Demo.name == "focus-steps", focus.phase == .idle, let task = store.data.tasks.first(where: { !$0.subtasks.isEmpty }) {
                focus.startSteps(task, steps: task.subtasks.enumerated().map { Subtask(id: $1.id, title: $1.title, minutes: 2 + $0 * 3) })
                return
            }
            guard ["focus-running", "focus-paused", "focus-plain"].contains(Demo.name), focus.phase == .idle else { return }
            if Demo.name != "focus-plain",
               let task = store.tasks(on: Date()).first(where: { store.status(of: $0, on: Date()) == nil && $0.minutes >= 20 }) {
                focus.attach(task)
            }
            focus.minutes = Demo.name == "focus-running" ? 25 : 1
            focus.start()
            if Demo.name == "focus-paused" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { focus.pause() }
            }
        }
    }

    // MARK: Top

    @available(iOS 26.0, *)
    @ToolbarContentBuilder private var buttons: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu { sounds } label: { topLabel(tuneIcon, tuneTitle, active: noise.kind != .off) }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if inSession {
                Button(action: switchAlarm) { topLabel(alarmIcon, alarmTitle, active: false) }
                    .accessibilityLabel("Sound when time is up")
                    .accessibilityValue(alarmTitle)
            } else {
                Menu { tasks } label: { topLabel("timer", taskTitle, active: focus.taskId != nil) }
            }
        }
    }

    private func topLabel(_ icon: String, _ title: String, active: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold))
            Text(title).font(.ui(17, .medium)).lineLimit(1)
        }
        .foregroundStyle(active ? Theme.hint : Theme.text)
        .padding(.horizontal, 6)
        .fixedSize()
    }

    private var topButtons: some View {
        HStack {
            Menu { sounds } label: { TopCapsule(icon: tuneIcon, title: tuneTitle, active: noise.kind != .off) }
            Spacer()
            if inSession {
                Button(action: switchAlarm) { TopCapsule(icon: alarmIcon, title: alarmTitle, active: false) }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Sound when time is up")
                    .accessibilityValue(alarmTitle)
            } else {
                Menu { tasks } label: { TopCapsule(icon: "timer", title: taskTitle, active: focus.taskId != nil) }
            }
        }
    }

    private let tuneIcon = "music.note"
    private var tuneTitle: String { noise.kind == .off ? "Tune in" : noise.kind.title }
    private var alarmIcon: String { focus.alarm ? "alarm.fill" : "alarm" }
    private var alarmTitle: String { focus.alarm ? "On" : "Off" }
    private var taskTitle: String { focus.taskId == nil ? "Pick a task" : "Change task" }

    private func switchAlarm() {
        Haptics.selection()
        focus.alarm.toggle()
    }

    private var sounds: some View {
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
    }

    @ViewBuilder private var tasks: some View {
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
    }

    private var titleBlock: some View {
        VStack(spacing: 8) {
            if focus.phase == .idle && focus.taskId != nil {
                Text(focus.emoji)
                    .font(.system(size: 24))
            }
            Text(title)
                .font(AppFont.display(focus.taskId == nil ? 36 : 29))
                .foregroundColor(Theme.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 30)
            if inSession, let step = focus.stepTitle {
                (Text(step).fontWeight(.semibold).foregroundColor(Theme.text)
                    + Text(focus.steps.count > 1 ? " · \(focus.steps.count - 1) more after this" : " · last step").foregroundColor(Theme.text.opacity(0.7)))
                    .font(.ui(16))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
            if inSession {
                Text(span)
                    .font(.ui(15.5, .medium))
                    .foregroundColor(Theme.text.opacity(0.78))
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: focus.taskId)
    }

    private var title: String {
        if focus.taskId != nil { return focus.label }
        return focus.phase == .finished ? "Nice focus ✨" : "Focus"
    }

    /// "2:04 PM → 2:29 PM"
    private var span: String {
        guard let start = focus.startDate else { return "" }
        if focus.phase == .paused { return "Started \(FocusView.time.string(from: start)) · paused" }
        guard let end = focus.endDate else { return "" }
        return "\(FocusView.time.string(from: start)) → \(FocusView.time.string(from: end))"
    }

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()

    /// What's left, as "24:07" or "1:02:30".
    private var clock: String {
        let left = Int(focus.remaining().rounded(.up))
        let h = left / 3600, m = (left / 60) % 60, s = left % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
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
        case .running, .paused:
            let paused = focus.phase == .paused
            HStack(spacing: 0) {
                if focus.stepTitle != nil {
                    sideButton("Next step", alignment: .trailing) {
                        Haptics.success()
                        focus.nextStep()
                    }
                } else {
                    sideButton("+ 1 min", alignment: .trailing) {
                        Haptics.light()
                        focus.addMinute()
                    }
                }
                Button {
                    Haptics.medium()
                    if paused { focus.resume() } else { focus.pause() }
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(Theme.onInverse)
                        .frame(width: 84, height: 50)
                        .background(Capsule().fill(Theme.inverse))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(paused ? "Resume" : "Pause")
                sideButton("End", alignment: .leading) { stopEarly() }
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
                        .font(.ui(15, .semibold))
                        .foregroundColor(Theme.text.opacity(0.85))
                        .padding(10)
                }
            }
            .padding(.horizontal, 30)
        }
    }

    private func sideButton(_ title: String, alignment: Alignment, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.ui(16, .semibold))
                .foregroundColor(Theme.text)
                .frame(width: 100, height: 50, alignment: alignment)
                .padding(alignment == .trailing ? .trailing : .leading, 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    private func stopEarly() {
        Haptics.medium()
        let task = focus.taskId
        store.addFocus(minutes: focus.stop(), task: task)
    }
}

// MARK: - Dial

/// Drag round the ring to choose how long.
struct FocusDial: View {
    let fraction: Double
    @Binding var minutes: Int

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring = size * 0.149
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(dark: 0x3A2E5E, light: 0xDAD2FD), Color(dark: 0x2A2246, light: 0xDFD8FD)], startPoint: .top, endPoint: .bottom))
                Circle()
                    .fill(Color(dark: 0x0E0C14, light: 0xFBFAFF))
                    .padding(ring)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.002, min(1, fraction))))
                    .stroke(Theme.arc, style: StrokeStyle(lineWidth: ring * 0.9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(ring / 2)
                TickMarks(fraction: fraction, inner: 0.78, outer: 0.92)
                    .stroke(Color(dark: 0x6E5BD0, light: 0x9E8CE6).opacity(0.75), lineWidth: 1.2)
                handle(size: size, ring: ring)
                labels(size: size, ring: ring)
                VStack(spacing: 0) {
                    Text("\(minutes)")
                        .font(AppFont.display(size * 0.215))
                        .foregroundColor(Theme.text)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: minutes)
                    Text("MINS")
                        .font(.ui(size * 0.074, .medium))
                        .tracking(0.6)
                        .foregroundColor(Theme.text)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in update(at: value.location, size: size) }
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
            .opacity(fraction > 0.04 ? 1 : 0)
    }

    private func labels(size: CGFloat, ring: CGFloat) -> some View {
        let r = size / 2 - ring - size * 0.08
        return ZStack {
            dialLabel("60").offset(y: -r)
            dialLabel("15").offset(x: r)
            dialLabel("30").offset(y: r)
            dialLabel("45").offset(x: -r)
        }
        .font(.ui(size * 0.07, .medium))
    }

    private func dialLabel(_ text: String) -> some View {
        Text(text).foregroundColor(Theme.tertiaryText)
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

/// A running session: the ring fills as time passes, round what you're focusing on.
struct FocusRing: View {
    let fraction: Double
    let emoji: String
    let color: Color
    /// Paused: the colours fade and the glow stops.
    let resting: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring = size * 0.149
            let done = min(1, max(0, fraction))
            ZStack {
                Circle()
                    .strokeBorder(Color(dark: 0x33294F, light: 0xDCD4FC), lineWidth: ring)
                Circle()
                    .fill(color)
                    .padding(ring)
                Text(emoji)
                    .font(.system(size: size * 0.27))
                    .opacity(resting ? 0.75 : 1)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.001, done)))
                    .stroke(Theme.arc, style: StrokeStyle(lineWidth: ring, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(ring / 2)
                // The tip of the ring points the way it's going.
                Image(systemName: "arrow.right")
                    .font(.system(size: ring * 0.36, weight: .semibold))
                    .foregroundColor(Color(hex: 0x4B38A6))
                    .offset(y: -(size - ring) / 2)
                    .rotationEffect(.degrees(done * 360))
            }
            .frame(width: size, height: size)
            .saturation(resting ? 0.55 : 1)
            .background(
                Circle()
                    .fill(RadialGradient(gradient: Gradient(colors: [Theme.arc.opacity(0.45), Theme.arc.opacity(0)]),
                                         center: .center, startRadius: size * 0.42, endRadius: size * 0.62))
                    .frame(width: size * 1.3, height: size * 1.3)
                    .scaleEffect(breathe ? 1.04 : 0.96)
                    .opacity(resting ? 0 : (breathe ? 1 : 0.55))
                    .animation(!resting && !reduceMotion ? .easeInOut(duration: 2.2).repeatForever(autoreverses: true) : .easeOut(duration: 0.4), value: breathe)
                    .animation(.easeInOut(duration: 0.5), value: resting)
                    .allowsHitTesting(false)
            )
            .animation(.linear(duration: 0.5), value: done)
            .animation(.easeInOut(duration: 0.3), value: resting)
            .onAppear { breathe = !resting }
            .onChange(of: resting) { on in breathe = !on }
        }
        .accessibilityElement()
        .accessibilityLabel("\(Int(min(1, max(0, fraction)) * 100)) percent done")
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
            Text(title).font(.ui(17, .medium)).lineLimit(1)
        }
        .foregroundColor(Theme.text)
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
                    .font(.ui(17, .bold))
                    .lineLimit(1)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
            }
            .foregroundColor(Theme.onInverse)
            .padding(.horizontal, 30)
            .frame(height: 48)
            .background(Capsule().fill(Theme.inverse))
        }
        .buttonStyle(PressableStyle())
    }
}
