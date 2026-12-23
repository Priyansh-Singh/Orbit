import Foundation
import AVFoundation

/// Visual countdown that keeps running while you switch tabs.
final class FocusTimer: ObservableObject {
    enum Phase: String, Codable { case idle, running, paused, finished }

    /// The timer the app uses. The Lock Screen's buttons and Siri reach it here.
    static let live = FocusTimer()

    @Published var phase: Phase = .idle
    @Published var minutes: Int = 15
    @Published private(set) var startDate: Date?
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval = 0
    @Published private(set) var sessionTotal: TimeInterval = 15 * 60
    @Published private(set) var now = Date()
    @Published private(set) var finishCount = 0
    @Published var taskId: UUID?
    @Published var label = ""
    @Published var emoji = ""
    @Published var color = 0
    /// Whether the phone plays a sound when the time is up. Remembered.
    @Published var alarm: Bool = (UserDefaults.standard.object(forKey: "focusAlarm") as? Bool) ?? true {
        didSet {
            UserDefaults.standard.set(alarm, forKey: "focusAlarm")
            scheduleEnd()
        }
    }

    /// Timed steps still to come. The first one is the one that's running.
    @Published private(set) var steps: [Subtask] = []
    /// Called when a timed step is over, so it can be ticked off, with the whole minutes it took.
    var onStepDone: ((_ step: UUID, _ task: UUID, _ minutes: Int) -> Void)?
    /// Called when a session ends by itself, with the whole minutes to count.
    var onFinished: ((_ minutes: Int) -> Void)?

    private var timer: Timer?

    init() { restore() }

    var sessionMinutes: Int { max(1, Int((sessionTotal / 60).rounded())) }

    func remaining(at date: Date? = nil) -> TimeInterval {
        let reference = date ?? now
        switch phase {
        case .idle: return TimeInterval(minutes * 60)
        case .running: return max(0, (endDate ?? reference).timeIntervalSince(reference))
        case .paused: return pausedRemaining
        case .finished: return 0
        }
    }

    /// Portion of the 60-minute dial to fill.
    var dialFraction: Double {
        switch phase {
        case .idle: return Double(minutes) / 60.0
        default: return min(1, remaining() / 3600.0)
        }
    }

    /// How much of the session is over, 0 to 1.
    var elapsedFraction: Double {
        switch phase {
        case .idle: return 0
        case .finished: return 1
        default: return sessionTotal > 0 ? min(1, max(0, 1 - remaining() / sessionTotal)) : 0
        }
    }

    var stepTitle: String? { steps.first?.title }

    func start() { start(at: Date()) }

    private func start(at date: Date) {
        sessionTotal = TimeInterval(minutes * 60)
        now = date
        startDate = now
        endDate = now.addingTimeInterval(sessionTotal)
        phase = .running
        scheduleEnd()
        startTicking()
        changed()
    }

    /// A task that starts its own timer: what's left of its time runs.
    func start(_ task: PlanTask, until end: Date) {
        attach(task)
        guard phase == .idle, end > Date() else { return }
        now = Date()
        startDate = now
        endDate = end
        sessionTotal = end.timeIntervalSince(now)
        phase = .running
        scheduleEnd()
        startTicking()
        changed()
    }

    /// Runs a task's timed steps one after the other.
    func startSteps(_ task: PlanTask, steps list: [Subtask]) {
        let timed = list.filter { ($0.minutes ?? 0) > 0 }
        guard let first = timed.first?.minutes else { return }
        attach(task)
        steps = timed
        minutes = min(60, first)
        start()
    }

    /// Ticks off the step that's running and goes on to the next one, or ends with the last.
    func nextStep() {
        guard !steps.isEmpty, let start = startDate else { return }
        let spent = phase == .paused ? sessionTotal - pausedRemaining : Date().timeIntervalSince(start)
        stepOver(at: Date(), minutes: max(0, Int(spent / 60)))
    }

    /// The next step begins when this one ended, so a list of steps keeps its pace while the phone is in a pocket.
    private func stepOver(at end: Date, minutes spent: Int) {
        guard let step = steps.first, let task = taskId else { return }
        steps.removeFirst()
        onStepDone?(step.id, task, steps.isEmpty ? 0 : spent)
        if let next = steps.first {
            minutes = min(60, max(1, next.minutes ?? 1))
            start(at: end)
        } else {
            finish(minutes: spent)
        }
    }

    private func finish(minutes: Int) {
        phase = .finished
        stopTicking()
        NotificationManager.shared.cancelFocusEnd()
        finishCount += 1
        changed()
        onFinished?(minutes)
    }

    func pause() {
        guard phase == .running else { return }
        pausedRemaining = remaining(at: Date())
        phase = .paused
        stopTicking()
        NotificationManager.shared.cancelFocusEnd()
        changed()
    }

    func resume() {
        guard phase == .paused else { return }
        now = Date()
        endDate = now.addingTimeInterval(pausedRemaining)
        phase = .running
        scheduleEnd()
        startTicking()
        changed()
    }

    /// Gives the running or paused session a little longer.
    func addMinute() {
        switch phase {
        case .running:
            guard let end = endDate else { return }
            endDate = end.addingTimeInterval(60)
            sessionTotal += 60
            scheduleEnd()
        case .paused:
            pausedRemaining += 60
            sessionTotal += 60
        case .idle, .finished:
            break
        }
        changed()
    }

    private func scheduleEnd() {
        guard phase == .running, let end = endDate else { return }
        if alarm {
            NotificationManager.shared.scheduleFocusEnd(at: end, title: label, steps: steps)
        } else {
            NotificationManager.shared.cancelFocusEnd()
        }
    }

    /// Ends early. Returns whole minutes actually focused.
    @discardableResult
    func stop() -> Int {
        let elapsed = sessionTotal - remaining(at: Date())
        reset()
        return max(0, Int(elapsed / 60))
    }

    func reset() {
        stopTicking()
        NotificationManager.shared.cancelFocusEnd()
        phase = .idle
        startDate = nil
        endDate = nil
        pausedRemaining = 0
        steps = []
        changed()
    }

    func attach(_ task: PlanTask) {
        if phase == .running || phase == .paused { return }
        taskId = task.id
        label = task.title
        emoji = task.emoji
        color = task.color
        minutes = min(60, max(1, task.minutes))
        steps = []
        phase = .idle
    }

    func detach() {
        taskId = nil
        label = ""
        emoji = ""
    }

    // MARK: Outside the app

    /// A running timer survives Orbit being closed: it's written down, and picked up again when Orbit opens.
    private struct Saved: Codable {
        var phase: Phase
        var minutes: Int
        var start: Date?
        var end: Date?
        var pausedRemaining: TimeInterval
        var sessionTotal: TimeInterval
        var taskId: UUID?
        var label: String
        var emoji: String
        var color: Int
        var steps: [Subtask]
    }

    private static let savedKey = "focus.session"

    /// Saves the timer and shows it on the Lock Screen.
    private func changed() {
        guard !Demo.isActive else { return }
        if phase == .running || phase == .paused {
            let saved = Saved(phase: phase, minutes: minutes, start: startDate, end: endDate, pausedRemaining: pausedRemaining,
                              sessionTotal: sessionTotal, taskId: taskId, label: label, emoji: emoji, color: color, steps: steps)
            UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.savedKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.savedKey)
        }
        FocusLive.show(liveState)
    }

    private func restore() {
        guard !Demo.isActive, let data = UserDefaults.standard.data(forKey: Self.savedKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            FocusLive.show(nil)
            return
        }
        minutes = saved.minutes
        startDate = saved.start
        endDate = saved.end
        pausedRemaining = saved.pausedRemaining
        sessionTotal = saved.sessionTotal
        taskId = saved.taskId
        label = saved.label
        emoji = saved.emoji
        color = saved.color
        steps = saved.steps
        phase = saved.phase
        // One that ran out in the meantime ends with the first tick, once the app is listening.
        if phase == .running { startTicking() }
        FocusLive.show(liveState)
    }

    private var liveState: FocusAttributes.ContentState? {
        guard phase != .idle, let start = startDate, let end = endDate else { return nil }
        return FocusAttributes.ContentState(title: label.isEmpty ? "Focus time" : label,
                                            emoji: emoji.isEmpty ? "✨" : emoji,
                                            color: TaskColor.rgb(color),
                                            step: steps.first?.title,
                                            next: steps.dropFirst().first?.title,
                                            start: start,
                                            end: end,
                                            pausedLeft: phase == .paused ? pausedRemaining : nil,
                                            finished: phase == .finished)
    }

    private func startTicking() {
        stopTicking()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTicking() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        now = Date()
        // More than one step can end while the app is asleep.
        while phase == .running, let end = endDate, end <= Date() {
            if steps.isEmpty { finish(minutes: sessionMinutes) } else { stepOver(at: end, minutes: sessionMinutes) }
        }
        if phase == .running { now = Date() }
    }
}

/// Generated focus sounds (no audio files needed).
final class NoisePlayer: ObservableObject {
    enum Kind: String, CaseIterable, Identifiable {
        case off, brown, pink, white
        var id: String { rawValue }

        var title: String {
            switch self {
            case .off: return "Off"
            case .brown: return "Brown noise"
            case .pink: return "Pink noise"
            case .white: return "White noise"
            }
        }

        var subtitle: String {
            switch self {
            case .off: return "Silence"
            case .brown: return "Deep, like a waterfall"
            case .pink: return "Soft, like steady rain"
            case .white: return "Bright, like a fan"
            }
        }
    }

    @Published private(set) var kind: Kind = .off

    private var engine: AVAudioEngine?
    private var source: AVAudioSourceNode?
    private let generator = NoiseGenerator()

    func play(_ newKind: Kind) {
        if newKind == .off {
            stop()
            return
        }
        generator.kind = newKind
        generator.target = 1
        if engine == nil { setUp() }
        kind = engine == nil ? .off : newKind
        NoisePlayer.isPlaying = kind != .off
    }

    /// Whether focus noise has the phone's audio, so a short sound doesn't take it over.
    private(set) static var isPlaying = false

    func stop() {
        NoisePlayer.isPlaying = false
        guard let engine = engine else {
            kind = .off
            return
        }
        generator.target = 0
        kind = .off
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self, self.kind == .off else { return }
            engine.stop()
            if let node = self.source { engine.detach(node) }
            self.engine = nil
            self.source = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func setUp() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let engine = AVAudioEngine()
        let outputFormat = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44_100
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let generator = self.generator
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for buffer in buffers {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                generator.fill(data, count: Int(frameCount))
            }
            return 0
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9
        do {
            try engine.start()
            self.engine = engine
            self.source = node
        } catch {
            self.engine = nil
        }
    }
}

final class NoiseGenerator {
    var kind: NoisePlayer.Kind = .brown
    var target: Float = 1

    private var gain: Float = 0
    private var brown: Float = 0
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
    private var seed: UInt32 = 0x2545F491

    private func white() -> Float {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return Float(seed >> 8) / Float(1 << 24) * 2 - 1
    }

    func fill(_ out: UnsafeMutablePointer<Float>, count: Int) {
        let mode = kind
        for i in 0..<count {
            gain += (target - gain) * 0.0004
            let w = white()
            var sample: Float
            switch mode {
            case .white, .off:
                sample = w * 0.18
            case .pink:
                b0 = 0.99886 * b0 + w * 0.0555179
                b1 = 0.99332 * b1 + w * 0.0750759
                b2 = 0.96900 * b2 + w * 0.1538520
                b3 = 0.86650 * b3 + w * 0.3104856
                b4 = 0.55000 * b4 + w * 0.5329522
                b5 = -0.7616 * b5 - w * 0.0168980
                sample = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.05
                b6 = w * 0.115926
            case .brown:
                brown = (brown + 0.02 * w) / 1.02
                sample = brown * 2.6
            }
            out[i] = sample * gain
        }
    }
}
