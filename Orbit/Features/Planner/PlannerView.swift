import SwiftUI
import PhotosUI
import Speech
import AVFoundation

struct PlannerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onAdded: () -> Void

    @StateObject private var speech = SpeechTranscriber()
    @State private var mode: PlannerMode = .planDay
    @State private var text = ""
    @State private var baseText = ""
    @State private var results: [ParsedTask] = []
    @State private var showResults = false
    @State private var float = false
    @State private var addedMessage: String?
    @ObservedObject private var gemini = Gemini.shared
    /// Gemini at work on what was written.
    @State private var thinking: Task<Void, Never>?
    /// Why the plan isn't Gemini's, when it should have been.
    @State private var note: String?
    @State private var fromGemini = false
    @State private var showGemini = false
    /// A picture for Gemini to read. Without Gemini its words go straight into the text field.
    @State private var photo: UIImage?
    @State private var reading = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var picked: PhotosPickerItem?
    @State private var photoProblem: String?
    @FocusState private var inputFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            ScreenBackground(top: Theme.plumTop, reach: 0.6)
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                if showResults {
                    resultsView
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    composeView
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            if let message = addedMessage {
                VStack {
                    Spacer()
                    Text(message)
                        .font(.ui(15, .semibold))
                        .foregroundColor(Theme.onInverse)
                        .padding(.horizontal, 20)
                        .frame(height: 42)
                        .background(Capsule().fill(Theme.inverse))
                        .padding(.bottom, 120)
                }
                .transition(.opacity)
            }
        }
        .onChange(of: speech.transcript) { value in
            guard speech.isRecording || !value.isEmpty else { return }
            text = baseText.isEmpty ? value : baseText + "\n" + value
        }
        .alert("Microphone", isPresented: Binding(get: { speech.errorMessage != nil }, set: { if !$0 { speech.errorMessage = nil } })) {
            Button("OK", role: .cancel) { speech.errorMessage = nil }
        } message: {
            Text(speech.errorMessage ?? "")
        }
        .onDisappear {
            speech.stop()
            thinking?.cancel()
        }
        .sheet(isPresented: $showGemini) { GeminiView() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { use($0) }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $showLibrary, selection: $picked, matching: .images)
        .onChange(of: picked) { item in
            guard let item = item else { return }
            picked = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    use(image)
                } else {
                    photoProblem = "Orbit couldn't open that picture."
                }
            }
        }
        .onAppear {
            if Demo.name == "planner-gemini-thinking" { FakeGemini.delay = 60 }
            if Demo.name == "planner-gemini-busy" { FakeGemini.script = [429, 429, 429] }
            if Demo.name.hasPrefix("planner-photo") { use(Demo.photo()) }
            if Demo.name == "planner-results" || Demo.name.hasPrefix("planner-gemini-") {
                text = Demo.brainDump
                mode = .planDay
                makePlan()
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            CircleIconButton(systemName: showResults || thinking != nil ? "chevron.left" : "xmark", size: 44) {
                if thinking != nil {
                    stopThinking()
                } else if showResults {
                    withAnimation(.easeInOut(duration: 0.3)) { showResults = false }
                } else {
                    speech.stop()
                    dismiss()
                }
            }
            Spacer()
            Text("BRAIN DUMP")
                .font(.ui(13, .semibold))
                .tracking(1.6)
                .foregroundColor(Theme.text)
                .padding(.horizontal, 18)
                .frame(height: 38)
                .liquidGlass(in: Capsule(), interactive: false)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
    }

    // MARK: Compose

    private var composeView: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    orb
                        .padding(.top, 40)
                    Text(thinking != nil ? "Sorting it all out…" : "Tell me everything you need to do. I'll turn it into a plan.")
                        .font(AppFont.display(22))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 36)
                        .padding(.top, 36)
                    Text(thinking != nil ? "Gemini is reading \(photo == nil ? "what you wrote" : "your photo"). This can take a few seconds." : "Messy is fine. Try: \"call mom, laundry tonight, finish report asap, gym at 6pm\"")
                        .font(.ui(13.5))
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                        .padding(.top, 12)
                    if thinking == nil {
                        modeChips
                            .padding(.top, 36)
                            .padding(.horizontal, 20)
                        geminiLine
                            .padding(.top, 14)
                            .padding(.horizontal, 20)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            if thinking != nil {
                Button {
                    Haptics.light()
                    stopThinking()
                    planHere()
                } label: {
                    LightCapsule(title: "Plan it without Gemini", icon: "forward.fill")
                }
                .buttonStyle(PressableStyle())
                .padding(.bottom, 24)
            } else {
                VStack(spacing: 8) {
                    if let photo = photo {
                        PhotoChip(image: photo, note: "Gemini will read this. The photo goes to Google.") {
                            withAnimation(.easeInOut(duration: 0.2)) { self.photo = nil }
                        }
                    } else if reading {
                        HStack(spacing: 10) {
                            ProgressView().tint(Theme.text)
                            Text("Reading your photo on this iPhone…")
                                .font(.ui(13.5))
                                .foregroundColor(Theme.secondaryText)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 6)
                    }
                    if let problem = photoProblem {
                        Text(problem)
                            .font(.ui(13.5))
                            .foregroundColor(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                    }
                    inputBar
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }
        }
    }

    /// Says that Gemini does the planning, or offers to set it up.
    private var geminiLine: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold))
            if gemini.isOn {
                Text("Planned by Gemini. What you add here goes to Google.")
                    .font(.ui(13))
            } else {
                Button {
                    Haptics.light()
                    showGemini = true
                } label: {
                    Text("Get a smarter plan with Gemini, free")
                        .font(.ui(14, .semibold))
                        .foregroundColor(Theme.hint)
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .foregroundColor(gemini.isOn ? Theme.secondaryText : Theme.hint)
    }

    private var orb: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [Color(hex: 0x8F74F5).opacity(0.5), Color.clear]),
                                     center: .center, startRadius: 10, endRadius: 120))
                .frame(width: 190, height: 190)
                .scaleEffect(speech.isRecording || thinking != nil ? 1.15 : 1)
            OrbView(palette: OrbPalette.of(7), size: 88, seed: 5, spinning: true)
                .offset(y: float ? -5 : 5)
            Image(systemName: speech.isRecording ? "waveform" : "sparkles")
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(Theme.text)
                .offset(y: float ? -5 : 5)
        }
        .frame(height: 160)
        .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: float)
        .animation(.easeInOut(duration: 0.4), value: speech.isRecording)
        .onAppear { float = true }
    }

    private var modeChips: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(PlannerMode.allCases) { m in
                Button {
                    Haptics.selection()
                    withAnimation(.easeInOut(duration: 0.2)) { mode = m }
                    inputFocused = true
                } label: {
                    HStack(spacing: 8) {
                        Text(m.emoji).font(.system(size: 15))
                        Text(m.title)
                            .font(.ui(15, .medium))
                            .foregroundColor(mode == m ? Theme.text : Theme.softText)
                        if mode == m {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Theme.hint)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(mode == m ? Theme.chipSelected : Theme.elevated))
                    .overlay(Capsule().stroke(mode == m ? Theme.hint.opacity(0.8) : Theme.track, lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 4) {
            photoButton
            TextField("", text: $text, prompt: Text(mode.prompt).foregroundColor(Theme.tertiaryText), axis: .vertical)
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
                .lineLimit(1...6)
                .focused($inputFocused)
                .padding(.vertical, 16)
            if speech.isRecording || (photo == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                Button {
                    Haptics.medium()
                    if !speech.isRecording {
                        baseText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        inputFocused = false
                    }
                    speech.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: speech.isRecording ? "stop.fill" : "waveform")
                            .font(.system(size: 13, weight: .bold))
                        Text(speech.isRecording ? "Stop" : "Speak")
                            .font(.ui(15, .bold))
                    }
                    .foregroundColor(Theme.onInverse)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Theme.inverse))
                }
                .buttonStyle(PressableStyle())
                .padding(9)
            } else {
                Button {
                    makePlan()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.onInverse)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.inverse))
                }
                .buttonStyle(PressableStyle())
                .padding(9)
            }
        }
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.elevated))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.track, lineWidth: 1))
    }

    /// Takes a photo or picks one. Hidden while speaking, when there's no room and no use for it.
    @ViewBuilder private var photoButton: some View {
        if speech.isRecording {
            Color.clear.frame(width: 16, height: 52)
        } else {
            Menu {
                if CameraView.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        Label("Take a photo", systemImage: "camera")
                    }
                }
                Button {
                    showLibrary = true
                } label: {
                    Label("Choose a photo", systemImage: "photo.on.rectangle")
                }
            } label: {
                Image(systemName: "camera")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Theme.softText)
                    .frame(width: 48, height: 52)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Add a photo of a list or a letter")
            .disabled(reading)
        }
    }

    private func use(_ image: UIImage) {
        let small = PhotoReader.shrink(image)
        photoProblem = nil
        if gemini.isOn {
            withAnimation(.easeInOut(duration: 0.2)) { photo = small }
            return
        }
        reading = true
        Task {
            let words = await PhotoReader.text(in: small)
            reading = false
            if words.isEmpty {
                Haptics.warning()
                photoProblem = "Orbit couldn't find any words in that photo. Gemini is better at handwriting."
            } else {
                Haptics.success()
                let before = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = before.isEmpty ? words : before + "\n" + words
            }
        }
    }

    /// Plans with the built-in rules. A photo is read on this iPhone first.
    private func planHere(note: String? = nil) {
        let (text, mode, photo) = (text, mode, photo)
        Task {
            var words = text
            if let photo = photo { words += "\n" + (await PhotoReader.text(in: photo)) }
            show(BrainDumpParser.parse(words, mode: mode), note: note)
        }
    }

    private func makePlan() {
        speech.stop()
        inputFocused = false
        guard let client = gemini.client else {
            planHere()
            return
        }
        Haptics.light()
        let (text, mode, tags) = (text, mode, store.tags)
        let jpeg = photo?.jpegData(compressionQuality: 0.8)
        let work = Task {
            do {
                let plan = try await client.plan(text, mode: mode, tags: tags, photo: jpeg)
                guard !Task.isCancelled else { return }
                show(plan, fromGemini: true)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                planHere(note: error.localizedDescription + " Orbit made this plan by itself.")
            }
        }
        withAnimation(.easeInOut(duration: 0.3)) { thinking = work }
    }

    private func stopThinking() {
        thinking?.cancel()
        withAnimation(.easeInOut(duration: 0.3)) { thinking = nil }
    }

    private func show(_ plan: [ParsedTask], fromGemini: Bool = false, note: String? = nil) {
        withAnimation(.easeInOut(duration: 0.3)) { thinking = nil }
        guard !plan.isEmpty else {
            Haptics.warning()
            // With only a photo, silence would look like a button that doesn't work.
            if photo != nil { photoProblem = note ?? "Orbit couldn't find anything to do in that photo." }
            return
        }
        Haptics.success()
        results = plan
        self.fromGemini = fromGemini
        self.note = note
        withAnimation(.easeInOut(duration: 0.3)) { showResults = true }
    }

    // MARK: Results

    private var resultsView: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(resultsTitle)
                        .font(AppFont.display(28))
                        .foregroundColor(Theme.text)
                        .padding(.top, 24)
                    Text("Tap to leave anything out. You can tweak tasks later.")
                        .font(.ui(14.5))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.bottom, 10)
                    if let note = note {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "info.circle").font(.system(size: 14, weight: .medium)).padding(.top, 1)
                            Text(note)
                                .font(.ui(13.5))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .foregroundColor(Theme.hint)
                        .padding(13)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.chipSelected.opacity(0.5)))
                        .padding(.bottom, 6)
                    }
                    ForEach($results) { $item in
                        resultRow($item)
                    }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, 20)
            }
            VStack(spacing: 10) {
                PrimaryButton(title: "Add \(includedCount) to my day", enabled: includedCount > 0) { addToDay() }
                Button {
                    addToTodo()
                } label: {
                    Text("Save to my To-do list instead")
                        .font(.ui(15, .semibold))
                        .foregroundColor(Theme.text.opacity(0.85))
                        .padding(8)
                }
                .disabled(includedCount == 0)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
    }

    private var resultsTitle: String {
        switch mode {
        case .organize: return "Here's what I heard"
        case .prioritize: return "Most important first"
        case .planDay: return "Here's your plan"
        }
    }

    private var includedCount: Int { results.filter { $0.include }.count }

    private func resultRow(_ item: Binding<ParsedTask>) -> some View {
        let task = item.wrappedValue
        return Button {
            Haptics.selection()
            item.wrappedValue.include.toggle()
        } label: {
            HStack(spacing: 10) {
                EmojiBadge(emoji: task.emoji, color: Color.task(abs(task.title.count * 7) % Pastel.allCases.count), size: 30, muted: !task.include)
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.ui(15, .semibold))
                        .foregroundColor(task.include ? Theme.text : Theme.tertiaryText)
                        .strikethrough(!task.include, color: Theme.tertiaryText)
                        .multilineTextAlignment(.leading)
                    Text(resultMeta(task))
                        .font(.ui(12))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer(minLength: 6)
                if task.priority == .high || task.priority == .low {
                    Image(systemName: task.priority.symbol ?? "circle")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.text)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(task.priority.pillColor))
                }
                CheckCircle(status: task.include ? .done : nil, size: 20)
            }
            .padding(.leading, 11.5)
            .padding(.trailing, 13)
            .padding(.vertical, 8.5)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    private func resultMeta(_ task: ParsedTask) -> String {
        var parts: [String] = []
        switch task.dayOffset {
        case 0: parts.append("Today")
        case 1: parts.append("Tomorrow")
        case 2...6: parts.append(Day.weekdayName(Day.add(task.dayOffset, to: Date())))
        default: parts.append(Day.shortTitle(Day.add(task.dayOffset, to: Date())))
        }
        if let start = task.startMinute {
            parts.append(Day.timeString(start))
        } else {
            parts.append(task.timeOfDay.label)
        }
        parts.append(Day.duration(task.minutes))
        if !task.steps.isEmpty { parts.append(task.steps.count == 1 ? "1 step" : "\(task.steps.count) steps") }
        if !task.tags.isEmpty { parts.append(task.tags.map { "#" + $0 }.joined(separator: " ")) }
        return parts.joined(separator: " · ")
    }

    private func addToDay() {
        let chosen = results.filter { $0.include }
        for (i, p) in chosen.enumerated() {
            let day = Day.add(p.dayOffset, to: Date())
            var task = PlanTask(title: p.title,
                                emoji: p.emoji,
                                color: (i * 3 + p.title.count) % Pastel.allCases.count,
                                minutes: p.minutes,
                                timeOfDay: p.timeOfDay,
                                startMinute: p.startMinute,
                                date: Day.key(day),
                                startDate: Day.key(day),
                                subtasks: p.steps.map { $0.subtask })
            if !p.tags.isEmpty { task.tags = p.tags }
            store.add(task)
        }
        finish(message: "Added \(chosen.count) to your plan ✨")
    }

    private func addToTodo() {
        let chosen = results.filter { $0.include }
        guard let list = store.lists.first(where: { $0.isDefault }) ?? store.lists.first else { return }
        for p in chosen {
            var item = TodoItem(title: p.title, emoji: p.emoji, priority: p.priority)
            // The built-in rules only guess a length, so that isn't kept on a list.
            if fromGemini { item.minutes = p.minutes }
            if !p.steps.isEmpty { item.subtasks = p.steps.map { $0.subtask } }
            if !p.tags.isEmpty { item.tags = p.tags }
            store.addItem(item, to: list.id)
        }
        finish(message: "Saved \(chosen.count) to To-do ✨")
    }

    private func finish(message: String) {
        Haptics.success()
        withAnimation(.easeInOut(duration: 0.25)) { addedMessage = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            onAdded()
            dismiss()
        }
    }
}

// MARK: - Speech to text

final class SpeechTranscriber: ObservableObject {
    @Published var isRecording = false
    @Published var transcript = ""
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()

    func toggle() {
        if isRecording { stop() } else { start() }
    }

    func start() {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self.errorMessage = "Speech recognition is off. You can turn it on in iPhone Settings > Orbit."
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else {
                            self.errorMessage = "Microphone access is off. You can turn it on in iPhone Settings > Orbit."
                            return
                        }
                        self.begin()
                    }
                }
            }
        }
    }

    private func begin() {
        guard let recognizer = recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognition isn't available right now."
            return
        }
        task?.cancel()
        task = nil

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            errorMessage = "Couldn't start the microphone."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            errorMessage = "Couldn't start recording."
            input.removeTap(onBus: 0)
            return
        }
        transcript = ""
        isRecording = true

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let result = result {
                    self.transcript = result.bestTranscription.formattedString
                }
                if error != nil || (result?.isFinal ?? false) {
                    self.stop()
                }
            }
        }
    }

    func stop() {
        guard isRecording || task != nil else { return }
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.finish()
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
