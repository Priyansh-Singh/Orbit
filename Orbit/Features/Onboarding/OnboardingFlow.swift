import SwiftUI
import UIKit
import SpriteKit
import UniformTypeIdentifiers

struct OnboardingFlow: View {
    @EnvironmentObject var store: AppStore

    enum Step: Int {
        case welcome, morning, afternoon, evening, celebrate, lists, tutorial, streak
    }

    @State private var step: Step = OnboardingFlow.demoStep
    @State private var forward = true
    @State private var name = Demo.isActive ? "Sam" : ""
    @State private var morningPicks: Set<String> = OnboardingFlow.demoPicks(.morning)
    @State private var afternoonPicks: Set<String> = OnboardingFlow.demoPicks(.afternoon)
    @State private var eveningPicks: Set<String> = OnboardingFlow.demoPicks(.evening)
    @State private var listPicks: Set<String> = Demo.name == "onb-lists" ? ["groceries", "cleaning"] : []
    @State private var showNotificationPrompt = Demo.name == "onb-notify"
    @State private var notificationsAllowed = false

    var body: some View {
        ZStack {
            stepView
                .id(step)
                .transition(.asymmetric(
                    insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
                ))
            if showNotificationPrompt {
                NotificationPrompt(sample: sampleReminder, onAllow: allowNotifications, onSkip: skipNotifications)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    @ViewBuilder private var stepView: some View {
        switch step {
        case .welcome:
            WelcomeStep(name: $name) { go(.morning) }
        case .morning:
            RoutineStep(tod: .morning, selection: $morningPicks, onBack: { back(.welcome) }, onNext: { go(.afternoon) })
        case .afternoon:
            RoutineStep(tod: .afternoon, selection: $afternoonPicks, onBack: { back(.morning) }, onNext: { go(.evening) })
        case .evening:
            RoutineStep(tod: .evening, selection: $eveningPicks, onBack: { back(.afternoon) }, onNext: { go(.celebrate) })
        case .celebrate:
            CelebrateStep(items: selectedItems) {
                withAnimation(.easeInOut(duration: 0.3)) { showNotificationPrompt = true }
            }
        case .lists:
            ListsPickerStep(selection: $listPicks, onBack: { back(.evening) }, onNext: { go(.tutorial) })
        case .tutorial:
            TutorialStep { go(.streak) }
        case .streak:
            StreakStep(onStart: { store.startStreak() }, onFinish: finish)
        }
    }

    private static var demoStep: Step {
        switch Demo.name {
        case "onb-morning": return .morning
        case "onb-afternoon": return .afternoon
        case "onb-evening": return .evening
        case "onb-celebrate", "onb-notify": return .celebrate
        case "onb-lists": return .lists
        case "onb-tutorial": return .tutorial
        case "onb-streak": return .streak
        default: return .welcome
        }
    }

    private static func demoPicks(_ tod: TimeOfDay) -> Set<String> {
        guard Demo.isActive, Demo.name != "onb-afternoon" else { return [] }
        if Demo.name == "onb-morning" { return tod == .morning ? ["m.wake", "m.teeth", "m.shower"] : [] }
        switch tod {
        case .morning: return Demo.morningPicks
        case .afternoon: return Demo.afternoonPicks
        case .evening: return Demo.eveningPicks
        case .anytime: return []
        }
    }

    private var selectedItems: [CatalogItem] {
        Catalog.morning.filter { morningPicks.contains($0.id) }
            + Catalog.afternoon.filter { afternoonPicks.contains($0.id) }
            + Catalog.evening.filter { eveningPicks.contains($0.id) }
    }

    private var sampleReminder: (String, String) {
        if let dinner = selectedItems.first(where: { $0.id == "e.dinner" }) { return (dinner.emoji, dinner.title) }
        if let first = selectedItems.first(where: { $0.tod == .evening }) { return (first.emoji, first.title) }
        return ("🥙", "Have dinner")
    }

    private func go(_ next: Step) {
        forward = true
        withAnimation(.easeInOut(duration: 0.35)) { step = next }
    }

    private func back(_ previous: Step) {
        forward = false
        withAnimation(.easeInOut(duration: 0.35)) { step = previous }
    }

    private func allowNotifications() {
        NotificationManager.shared.requestPermission { granted in
            notificationsAllowed = granted
            withAnimation(.easeInOut(duration: 0.3)) { showNotificationPrompt = false }
            go(.lists)
        }
    }

    private func skipNotifications() {
        notificationsAllowed = false
        withAnimation(.easeInOut(duration: 0.3)) { showNotificationPrompt = false }
        go(.lists)
    }

    private func finish() {
        store.completeOnboarding(name: name,
                                 routine: selectedItems,
                                 listTemplateIds: listPicks,
                                 notifications: notificationsAllowed)
        store.refreshNotificationStatus()
    }
}

// MARK: - Welcome

struct WelcomeStep: View {
    @EnvironmentObject var cloud: SyncEngine
    @Binding var name: String
    var onNext: () -> Void

    @FocusState private var focused: Bool
    @State private var appear = false
    @State private var restoring = false
    @State private var restoreMessage: String?
    @State private var showGitHub = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.purpleTop, reach: 0.55)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer()
                        OrbView(palette: OrbPalette.of(0), size: 124, seed: 2, spinning: true)
                            .scaleEffect(appear ? 1 : 0.6)
                            .opacity(appear ? 1 : 0)
                        Spacer()
                    }
                    .padding(.top, 36)
                    .padding(.bottom, 38)
                    Text("A calmer way\nto plan your day")
                        .font(AppFont.display(36))
                        .foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Orbit turns your day into small, visual steps. Built for busy, wonderful brains.")
                        .font(.system(size: 17))
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.top, 16)
                        .fixedSize(horizontal: false, vertical: true)
                    FieldLabel(text: "What should we call you?")
                        .padding(.top, 34)
                        .padding(.bottom, 9)
                    TextField("", text: $name, prompt: Text("Your name").foregroundColor(Theme.tertiaryText))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.continue)
                        .focused($focused)
                        .onSubmit { onNext() }
                        .padding(.horizontal, 16)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.chip))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(focused ? Theme.hint : Theme.chipBorder, lineWidth: 1))
                    Menu {
                        Button {
                            focused = false
                            showGitHub = true
                        } label: {
                            Label("From GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                        }
                        Button {
                            focused = false
                            // Let the menu close before the folder picker opens.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                FolderPicker.shared.present { url in
                                    if let url = url { restore(url) }
                                }
                            }
                        } label: {
                            Label("From a folder in Files", systemImage: "folder")
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if restoring {
                                ProgressView().tint(Theme.hint)
                            } else {
                                Image(systemName: "arrow.down.circle")
                            }
                            Text("Already use Orbit? Restore your data")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.hint)
                    }
                    .disabled(restoring)
                    .padding(.top, 20)
                    Spacer(minLength: 140)
                }
                .padding(.horizontal, 22)
            }
            .scrollDismissesKeyboard(.interactively)
            PrimaryButton(title: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Skip for now" : "Continue") {
                focused = false
                onNext()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.15)) { appear = true }
        }
        .sheet(isPresented: $showGitHub) {
            GitHubSyncView(purpose: .restore)
                .environmentObject(cloud)
        }
        .alert("Restore from a folder", isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
            Button("OK", role: .cancel) { restoreMessage = nil }
        } message: {
            Text(restoreMessage ?? "")
        }
    }

    private func restore(_ url: URL) {
        restoring = true
        cloud.inspect(url) { inspected in
            restoring = false
            switch inspected {
            case .success(.some(let envelope)):
                Haptics.success()
                cloud.connect(url, choice: .useFolderCopy, remote: envelope)
            case .success(.none):
                restoreMessage = "There's no Orbit data in that folder yet. Pick the folder you chose on your other device, or set up Orbit here and turn on sync in Settings."
            case .failure:
                restoreMessage = "Orbit couldn't read that folder."
            }
        }
    }
}

// MARK: - Routine picker

struct RoutineStep: View {
    let tod: TimeOfDay
    @Binding var selection: Set<String>
    var onBack: () -> Void
    var onNext: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.purpleTop)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    BackChevron(action: onBack)
                        .padding(.bottom, 10)
                    Pill(tod: tod)
                    Text("Build your\n\(tod.label.lowercased()) routine")
                        .font(AppFont.display(36))
                        .foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 19)
                    Text("Pick what fits your \(tod.label.lowercased()). You can change it later.")
                        .font(.system(size: 17))
                        .foregroundColor(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                    FlowLayout(spacing: 14, lineSpacing: 16) {
                        ForEach(Catalog.items(for: tod)) { item in
                            Button {
                                toggle(item.id)
                            } label: {
                                ChoiceChip(emoji: item.emoji, title: item.title, selected: selection.contains(item.id))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.top, 29)
                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 22)
                .padding(.top, 4)
            }
            bottomButton
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
        }
    }

    @ViewBuilder private var bottomButton: some View {
        if selection.isEmpty {
            PrimaryButton(title: "Suggest for me", leading: "✨") { suggest() }
        } else {
            PrimaryButton(title: "Continue", action: onNext)
        }
    }

    private func toggle(_ id: String) {
        Haptics.selection()
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    private func suggest() {
        let ids = Catalog.suggested(for: tod)
        for (i, id) in ids.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.08) {
                Haptics.selection()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    _ = selection.insert(id)
                }
            }
        }
    }
}

struct BackChevron: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 36, height: 36)
                .contentShape(Circle())
                .liquidGlass(in: Circle())
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Celebration pile

struct CelebrateStep: View {
    let items: [CatalogItem]
    var onNext: () -> Void

    @State private var scene: PileScene?
    @State private var showText = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.purpleTop)
            GeometryReader { geo in
                ZStack {
                    if let scene = scene {
                        SpriteView(scene: scene, options: [.allowsTransparency])
                    }
                }
                .onAppear {
                    if scene == nil {
                        let balls = items.map { ($0.emoji, Pastel.of($0.color).uiColor) }
                        scene = PileScene.make(size: geo.size, items: balls)
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            VStack {
                Spacer()
                Text("Great plan! I've added\nthem to your day.")
                    .font(AppFont.display(28))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .opacity(showText ? 1 : 0)
                    .offset(y: showText ? 0 : 12)
                Spacer()
                Spacer()
            }
            GlassButton(title: "Continue", action: onNext)
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
        }
        .onAppear {
            Haptics.success()
            withAnimation(.easeOut(duration: 0.7).delay(0.1)) { showText = true }
        }
    }
}

// MARK: - Notification prompt

struct NotificationPrompt: View {
    let sample: (String, String)
    var onAllow: () -> Void
    var onSkip: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 0) {
                fakeNotification
                    .padding(.bottom, 32)
                Text("Never miss a task! Turn on notifications")
                    .font(AppFont.display(27))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("We'll nudge you with gentle reminders, so you can stay on top of your day.")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                Button(action: onAllow) {
                    Text("Allow notifications")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Capsule().fill(Color(hex: 0xF7F3EF)))
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 22)
                Button(action: onSkip) {
                    Text("Skip for now")
                        .font(.system(size: 15, weight: .semibold))
                        .underline()
                        .foregroundColor(.white)
                        .padding(10)
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .padding(.bottom, 14)
            .background(
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(Color(hex: 0x19191B))
                    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
                    .ignoresSafeArea(edges: .bottom)
            )
            .padding(.horizontal, 8)
            .offset(y: shown ? 0 : 600)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { shown = true }
        }
    }

    private var fakeNotification: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: 0x1F1F22))
                .frame(height: 58)
                .padding(.horizontal, 26)
                .offset(y: 18)
            HStack(spacing: 12) {
                EmojiBadge(emoji: sample.0, color: Color(hex: 0x6E9FC9), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sample.1).font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                    Text("Starts in 10 mins").font(.system(size: 13.5)).foregroundColor(.white.opacity(0.85))
                }
                Spacer()
                Text("Now")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(14)
            .frame(height: 66)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: 0x121213)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color(hex: 0x2A2A2C), lineWidth: 1))
        }
    }
}

// MARK: - Lists picker

struct ListsPickerStep: View {
    @Binding var selection: Set<String>
    var onBack: () -> Void
    var onNext: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.purpleTop)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    BackChevron(action: onBack)
                        .padding(.bottom, 14)
                    Text("Create your first lists")
                        .font(AppFont.display(36))
                        .foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pick a few lists for tasks you'll add later.")
                        .font(.system(size: 17))
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.top, 14)
                    FlowLayout(spacing: 14, lineSpacing: 16) {
                        ForEach(Catalog.lists) { template in
                            Button {
                                Haptics.selection()
                                if selection.contains(template.id) { selection.remove(template.id) } else { selection.insert(template.id) }
                            } label: {
                                ChoiceChip(emoji: template.emoji, title: template.name, selected: selection.contains(template.id))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.top, 30)
                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 22)
                .padding(.top, 4)
            }
            Group {
                if selection.isEmpty {
                    PrimaryButton(title: "Suggest for me", leading: "✨") { suggest() }
                } else {
                    PrimaryButton(title: "Continue", action: onNext)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
    }

    private func suggest() {
        for (i, id) in Catalog.suggestedLists.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.08) {
                Haptics.selection()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    _ = selection.insert(id)
                }
            }
        }
    }
}
