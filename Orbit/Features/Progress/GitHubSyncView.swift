import SwiftUI
import UIKit

/// Sets up sync through a private GitHub repository: the user makes a repo and a token, pastes both here.
/// Works with any signing certificate, because Orbit only makes ordinary web requests.
struct GitHubSyncView: View {
    enum Purpose {
        /// From Settings: ask what to do if the repo already has data.
        case setUp
        /// From the welcome screen: take the repo's copy.
        case restore
    }

    var purpose: Purpose = .setUp
    var initialRepo: String = ""

    @EnvironmentObject var cloud: SyncEngine
    @Environment(\.dismiss) private var dismiss

    @State private var repoText = ""
    @State private var token = ""
    @State private var step: Step = .form
    @State private var checkToken = UUID()
    @FocusState private var focus: Field?

    private enum Field {
        case repo, token
    }

    private enum Step {
        case form
        case checking
        case found(FolderSnapshot, SyncEngine.Location)
        case empty(SyncEngine.Location)
        case failed(String)
    }

    static let newRepoURL = URL(string: "https://github.com/new")!
    static let newTokenURL = URL(string: "https://github.com/settings/personal-access-tokens/new")!

    private var target: GitHubTarget? { GitHubTarget.parse(repoText) }
    private var trimmedToken: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canConnect: Bool { target != nil && !trimmedToken.isEmpty && !isChecking }

    private var isChecking: Bool {
        if case .checking = step { return true }
        return false
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(purpose == .restore ? "Restore from GitHub" : "Sync with GitHub")
                        .font(AppFont.display(28))
                        .foregroundColor(.white)
                    Spacer()
                    CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
                }
                .padding(.top, 24)

                Text("Orbit keeps a small file for each device in a private GitHub repository. It's free, and every save is a commit you can look back at.")
                    .font(.system(size: 15))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 0) {
                    SetupStepRow(number: 1, title: "Make a private repository",
                                 detail: "Name it something like orbit-data, set it to Private and tick Add a README. Use the same one on every device.",
                                 link: ("Open GitHub", Self.newRepoURL))
                    SetupStepDivider()
                    SetupStepRow(number: 2, title: "Make a token for it",
                                 detail: "Under Repository access choose Only select repositories and pick that repository. Under Permissions, add Contents and set it to Read and write.",
                                 link: ("Open token page", Self.newTokenURL))
                    SetupStepDivider()
                    SetupStepRow(number: 3, title: "Paste both here", detail: "The token stays on this iPhone. Orbit only uses it for that repository.", link: nil)
                }
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))

                VStack(alignment: .leading, spacing: 9) {
                    FieldLabel(text: "Repository")
                    TextField("", text: $repoText, prompt: Text("you/orbit-data").foregroundColor(Theme.tertiaryText))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.next)
                        .focused($focus, equals: .repo)
                        .onSubmit { focus = .token }
                        .modifier(FieldStyle(focused: focus == .repo))
                    if !repoText.isEmpty && target == nil {
                        Text("Write it as owner/name, like you/orbit-data.")
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.danger)
                    }
                }

                VStack(alignment: .leading, spacing: 9) {
                    FieldLabel(text: "Token")
                    HStack(spacing: 8) {
                        SecureField("", text: $token, prompt: Text("github_pat_…").foregroundColor(Theme.tertiaryText))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .focused($focus, equals: .token)
                            .onSubmit { if canConnect { check() } }
                        Button {
                            if let text = UIPasteboard.general.string {
                                token = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                Haptics.light()
                            }
                        } label: {
                            Text("Paste")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Theme.hint)
                        }
                        .buttonStyle(.plain)
                    }
                    .modifier(FieldStyle(focused: focus == .token))
                }

                stepView

                Spacer(minLength: 30)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .onAppear { if repoText.isEmpty { repoText = initialRepo } }
    }

    // MARK: Steps

    @ViewBuilder
    private var stepView: some View {
        switch step {
        case .form:
            PrimaryButton(title: "Connect", enabled: canConnect) { check() }
        case .checking:
            HStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("Checking \(target?.fullName ?? "the repository")…")
                    .font(.system(size: 14.5))
                    .foregroundColor(Theme.secondaryText)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
        case .found(let snapshot, let location):
            VStack(alignment: .leading, spacing: 10) {
                Text("This repository already has Orbit data")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundColor(.white)
                Text("Saved from \(snapshot.deviceName) \(relativeDate(snapshot.updatedAt)) with \(snapshot.data.tasks.count) tasks. New device? Use GitHub's copy.")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                choiceButton("Use GitHub's copy", primary: true) { start(location, .useFolderCopy, snapshot) }
                choiceButton("Merge both") { start(location, .mergeBoth, snapshot) }
                choiceButton("Keep only this device's data", destructive: true) { start(location, .keepThisDevice, snapshot) }
                cancelButton
            }
        case .empty(let location):
            VStack(alignment: .leading, spacing: 10) {
                Text("There's no Orbit data in \(location.name) yet. Turn on GitHub sync on the device that has your tasks first, then restore here.")
                    .font(.system(size: 13.5))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                choiceButton("Start syncing this device anyway") { start(location, .keepThisDevice, nil) }
                cancelButton
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 12) {
                Text(message)
                    .font(.system(size: 13.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: "Try again", enabled: canConnect) { check() }
            }
        }
    }

    private func check() {
        guard let target = target else { return }
        focus = nil
        let location = SyncEngine.Location.gitHub(target, token: trimmedToken)
        let token = UUID()
        checkToken = token
        withAnimation(.easeInOut(duration: 0.2)) { step = .checking }
        cloud.inspect(location) { result in
            guard checkToken == token else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                switch result {
                case .failure(let error):
                    Haptics.warning()
                    step = .failed(SyncEngine.describe(error))
                case .success(.none):
                    if purpose == .restore {
                        step = .empty(location)
                    } else {
                        start(location, .keepThisDevice, nil)
                    }
                case .success(.some(let snapshot)):
                    if purpose == .restore {
                        start(location, .useFolderCopy, snapshot)
                    } else {
                        step = .found(snapshot, location)
                    }
                }
            }
        }
    }

    private func start(_ location: SyncEngine.Location, _ choice: SyncEngine.StartChoice, _ snapshot: FolderSnapshot?) {
        checkToken = UUID()
        cloud.connect(location, choice: choice, remote: snapshot)
        Haptics.success()
        dismiss()
    }

    // MARK: Pieces

    private var cancelButton: some View {
        Button {
            checkToken = UUID()
            withAnimation(.easeInOut(duration: 0.2)) { step = .form }
        } label: {
            Text("Cancel")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Theme.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        }
        .buttonStyle(.plain)
    }

    private func choiceButton(_ title: String, primary: Bool = false, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(destructive ? Theme.danger : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(primary ? Theme.button : Theme.elevated))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(primary ? Theme.buttonBorder : Theme.elevatedBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct FieldStyle: ViewModifier {
    let focused: Bool

    func body(content: Content) -> some View {
        content
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 15)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.chip))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(focused ? Theme.hint : Theme.chipBorder, lineWidth: 1))
    }
}

/// One numbered step of a setup page, with a link to where it's done.
struct SetupStepRow: View {
    let number: Int
    let title: String
    let detail: String
    let link: (String, URL)?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.accent.opacity(0.35)))
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundColor(.white)
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let link = link {
                    Link(destination: link.1) {
                        HStack(spacing: 5) {
                            Text(link.0)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.hint)
                    }
                    .padding(.top, 3)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(15)
    }
}

struct SetupStepDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(hex: 0x262628))
            .frame(height: 1)
            .padding(.leading, 51)
    }
}
