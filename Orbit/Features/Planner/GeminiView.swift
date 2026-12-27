import SwiftUI
import UIKit

/// Whether Gemini helps with planning, and the key it uses. The key stays in this device's Keychain and isn't synced.
@MainActor
final class Gemini: ObservableObject {
    static let shared = Gemini()
    private static let account = "gemini"

    @Published private(set) var key: String?
    private let session: URLSession

    var isOn: Bool { key != nil }
    var client: GeminiClient? { key.map { GeminiClient(key: $0, session: session) } }

    private init() {
        if Demo.isActive {
            session = FakeGemini.session()
            key = Demo.name.contains("gemini") && Demo.name != "settings-gemini-setup" ? FakeGemini.key : nil
        } else {
            session = .shared
            key = TokenVault.load(account: Self.account)
        }
    }

    /// Checks the key with Google, then keeps it.
    func turnOn(with key: String) async throws {
        try await GeminiClient(key: key, session: session).check()
        if !Demo.isActive { TokenVault.save(key, account: Self.account) }
        self.key = key
    }

    func turnOff() {
        if !Demo.isActive { TokenVault.delete(account: Self.account) }
        key = nil
    }
}

/// Where the key is pasted, with what it costs and what gets sent.
struct GeminiView: View {
    @ObservedObject private var gemini = Gemini.shared
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var checking = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Plan with Gemini")
                        .font(AppFont.display(28))
                        .foregroundColor(Theme.text)
                    Spacer()
                    CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
                }
                .padding(.top, 24)

                Text("Gemini is Google's AI. With your own free key, it turns a messy brain dump, or a photo of a list or a letter, into tasks with times and lengths, and breaks a task into tiny steps when you're stuck.")
                    .font(.ui(15))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 0) {
                    SetupStepRow(number: 1, title: "Make a free key",
                                 detail: "Sign in with your Google account and choose Create API key. It doesn't need a payment card.",
                                 link: ("Open Google AI Studio", GeminiClient.keyPage))
                    SetupStepDivider()
                    SetupStepRow(number: 2, title: "Paste it here", detail: "The key stays on this iPhone. Paste it on your other devices too if you want it there.", link: nil)
                }
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))

                VStack(alignment: .leading, spacing: 9) {
                    FieldLabel(text: "Key")
                    HStack(spacing: 8) {
                        SecureField("", text: $key, prompt: Text(gemini.isOn ? "Paste a new key" : "Paste your key").foregroundColor(Theme.tertiaryText))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .focused($focused)
                            .onSubmit { save() }
                        Button {
                            if let text = UIPasteboard.general.string {
                                key = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                Haptics.light()
                            }
                        } label: {
                            Text("Paste")
                                .font(.ui(14, .semibold))
                                .foregroundColor(Theme.hint)
                        }
                        .buttonStyle(.plain)
                    }
                    .modifier(FieldStyle(focused: focused))
                    if let problem = problem {
                        Text(problem)
                            .font(.ui(13.5))
                            .foregroundColor(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if checking {
                    HStack(spacing: 12) {
                        ProgressView().tint(Theme.text)
                        Text("Checking the key with Google…")
                            .font(.ui(14.5))
                            .foregroundColor(Theme.secondaryText)
                    }
                    .frame(height: 48)
                } else {
                    PrimaryButton(title: gemini.isOn ? "Change the key" : "Turn on", enabled: !trimmed.isEmpty) { save() }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("What Google gets")
                        .font(.ui(14.5, .semibold))
                        .foregroundColor(Theme.text)
                    Text("Orbit sends only what you ask about: the brain dump or photo to plan, with the names of your tags; the name, length and steps of a task you break down; the name of a goal it drafts; and what you wrote about a task you did part of. If you let it guess points, it also gets the name and length of each new task, and Claude's short guide to your prices. It never sends the rest of your planner.")
                    Text("On the free tier, Google can use what you send to improve its products, and people there may read it. Leave out anything private.")
                }
                .font(.ui(13.5))
                .foregroundColor(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))

                Spacer(minLength: 30)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
    }

    private func save() {
        guard !trimmed.isEmpty, !checking else { return }
        let key = trimmed
        focused = false
        problem = nil
        checking = true
        Task {
            do {
                try await gemini.turnOn(with: key)
                Haptics.success()
                dismiss()
            } catch {
                Haptics.warning()
                problem = error.localizedDescription
            }
            checking = false
        }
    }
}

/// Asks Gemini for a few tiny steps, and adds them. Shown only when Gemini is on.
struct BreakItDownButton: View {
    let title: String
    let minutes: Int?
    let steps: [Subtask]
    var onAdd: ([Subtask]) -> Void
    var onUndo: (Set<UUID>) -> Void

    @ObservedObject private var gemini = Gemini.shared
    @State private var work: Task<Void, Never>?
    @State private var added: Set<UUID> = []
    @State private var problem: String?

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canUndo: Bool { !added.isEmpty && steps.contains { added.contains($0.id) } }

    var body: some View {
        if gemini.isOn && cleanTitle.count >= 2 && (steps.count < 12 || canUndo) {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    if canUndo { undo() } else if work == nil { start() }
                } label: {
                    HStack(spacing: 8) {
                        if work != nil {
                            ProgressView().tint(Theme.hint).scaleEffect(0.8)
                        } else {
                            Image(systemName: canUndo ? "arrow.uturn.backward" : "sparkles").font(.system(size: 13, weight: .bold))
                        }
                        Text(work != nil ? "Finding tiny steps…" : canUndo ? "Undo these steps" : steps.isEmpty ? "Break it down for me" : "Suggest more steps")
                            .font(.ui(14.5, .semibold))
                    }
                    .foregroundColor(Theme.hint)
                    .padding(.horizontal, 6)
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint(canUndo ? "" : "Sends the task's name to Gemini")
                if let problem = problem {
                    Text(problem)
                        .font(.ui(13))
                        .foregroundColor(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onDisappear { work?.cancel() }
            .onAppear {
                if Demo.name == "detail-gemini" || Demo.name == "editor-gemini" { start() }
            }
        }
    }

    private func start() {
        guard let client = gemini.client else { return }
        Haptics.light()
        problem = nil
        work = Task {
            do {
                let found = try await client.steps(for: cleanTitle, minutes: minutes, existing: steps.map { $0.title })
                guard !Task.isCancelled else { return }
                let new = found.map { $0.subtask }
                added = Set(new.map { $0.id })
                Haptics.success()
                withAnimation(.easeInOut(duration: 0.25)) { onAdd(new) }
            } catch is CancellationError {
            } catch {
                Haptics.warning()
                problem = error.localizedDescription + " Try again in a little while."
            }
            work = nil
        }
    }

    private func undo() {
        Haptics.light()
        withAnimation(.easeInOut(duration: 0.2)) { onUndo(added) }
        added = []
    }
}
