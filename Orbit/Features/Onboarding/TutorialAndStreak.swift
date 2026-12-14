import SwiftUI

// MARK: - Practice: complete and skip

struct TutorialStep: View {
    var onNext: () -> Void

    private enum Phase { case complete, skip, done }

    @State private var phase: Phase = .complete
    @State private var brushDone = false
    @State private var showerSkipped = false
    @State private var hint = "Tap 'Brush teeth' once to complete it."
    @State private var confetti = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.navyTop)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(AppFont.display(33))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 36)
                    .id("title-\(title)")
                    .transition(.opacity)
                Text(subtitle)
                    .font(.system(size: 17))
                    .foregroundColor(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                    .id("sub-\(subtitle)")
                    .transition(.opacity)
                Spacer()
                practice
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 22)
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            PrimaryButton(title: "Continue", enabled: phase == .done, action: onNext)
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Pill(tod: .morning, large: true)
            TaskCard(emoji: "🪥", title: "Brush teeth", meta: "5m", color: Pastel.lime.color,
                     status: brushDone ? .done : nil,
                     highlighted: phase == .complete,
                     onCheck: completeBrush, onSkip: completeBrush)
            TaskCard(emoji: "🛁", title: "Shower", meta: "10m", color: Pastel.lavender.color,
                     status: showerSkipped ? .skipped : nil,
                     highlighted: phase == .skip,
                     onCheck: singleTapShower, onSkip: skipShower)
            Text(hint)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Theme.hint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 22)
                .id(hint)
                .transition(.opacity)
        }
    }

    private var title: String {
        switch phase {
        case .complete: return "First try checking off a task"
        case .skip: return "Now try skipping a task"
        case .done: return "That's how it works"
        }
    }

    private var subtitle: String {
        switch phase {
        case .complete: return "Tap the circle next to 'Brush teeth' to complete this practice task."
        case .skip: return "Tap the circle next to 'Shower' twice quickly to skip this practice task."
        case .done: return "Check off what you've done. Skip what you don't need today."
        }
    }

    private func completeBrush() {
        guard phase == .complete else { return }
        Haptics.success()
        confetti += 1
        withAnimation(.easeInOut(duration: 0.35)) {
            brushDone = true
            hint = "Nice, you completed a task"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeInOut(duration: 0.35)) { phase = .skip }
        }
    }

    private func singleTapShower() {
        guard phase == .skip else { return }
        Haptics.warning()
        withAnimation { hint = "Almost! Tap twice, quickly ✌️" }
    }

    private func skipShower() {
        guard phase == .skip else { return }
        Haptics.medium()
        withAnimation(.easeInOut(duration: 0.35)) {
            showerSkipped = true
            hint = "Great, the task is now skipped"
            phase = .done
        }
    }
}

// MARK: - First streak

struct StreakStep: View {
    var onStart: () -> Void
    var onFinish: () -> Void

    @State private var unlocked = false
    @State private var drift = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenBackground(top: Theme.navyTop)
            VStack(alignment: .leading, spacing: 0) {
                Text(unlocked ? "You're on your way ✨" : "Your first streak starts today")
                    .font(AppFont.display(36))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 34)
                Text(unlocked ? "Keep going. You're already building momentum." : "One small step at a time. We'll celebrate every step with you.")
                    .font(.system(size: 17))
                    .foregroundColor(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                Spacer()
                HStack {
                    Spacer()
                    orb
                    Spacer()
                }
                VStack(spacing: 8) {
                    Text(Milestone.all[0].name)
                        .font(AppFont.serif(16))
                        .foregroundColor(.white)
                    Text(unlocked ? "YOUR FIRST MILESTONE" : "READY TO UNLOCK?")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(2.5)
                        .foregroundColor(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 22)
            Group {
                if unlocked {
                    PrimaryButton(title: "Continue", action: onFinish)
                        .transition(.opacity)
                } else {
                    SlideToConfirm(title: "Slide to start my streak") {
                        withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { unlocked = true }
                        onStart()
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
        .onAppear { drift = true }
    }

    private var orb: some View {
        OrbView(palette: OrbPalette.of(0), size: 212, seed: 1, glow: unlocked, spinning: unlocked)
            .blur(radius: unlocked ? 0 : 20)
            .scaleEffect(unlocked ? 1.0 : 0.86)
            .rotationEffect(.degrees(drift ? 6 : -6))
            .animation(.easeInOut(duration: 5).repeatForever(autoreverses: true), value: drift)
            .background(
                Circle()
                    .fill(RadialGradient(gradient: Gradient(colors: [Color(hex: 0x6B55D6).opacity(0.5), Color.clear]),
                                         center: .center, startRadius: 40, endRadius: 200))
                    .frame(width: 380, height: 380)
                    .opacity(unlocked ? 1 : 0)
                    .allowsHitTesting(false)
            )
            .frame(height: 250)
    }
}
