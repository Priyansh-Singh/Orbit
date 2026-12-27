import SwiftUI
import UIKit
import UserNotifications
import UniformTypeIdentifiers

struct PendingFolder: Identifiable {
    let id = UUID()
    let url: URL
    let snapshot: FolderSnapshot
}

/// What happened after a folder was picked, shown inside the Sync section.
/// (A dialog shown while the folder picker is still closing can be dropped by iOS.)
enum FolderStep {
    case checking(String)
    case found(PendingFolder)
    case failed(String)
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var cloud: SyncEngine
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var confirmReset = false
    @State private var confirmClearGame = false
    @State private var folderStep: FolderStep?
    @State private var checkToken = UUID()
    @State private var confirmStopSync = false
    @State private var showGitHub = false
    @State private var showGemini = false
    @State private var showWidgets = false
    @ObservedObject private var gemini = Gemini.shared

    private let leadOptions = [0, 5, 10, 15, 30]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    if NativeBar.isOn {
                        Color.clear.frame(height: 0)
                    } else {
                        HStack {
                            Text("Settings")
                                .font(AppFont.display(28))
                                .foregroundColor(Theme.text)
                            Spacer()
                            CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
                        }
                        .padding(.top, 24)
                    }

                    group(title: "You") {
                        TextField("", text: $name, prompt: Text("Your name").foregroundColor(Theme.tertiaryText))
                            .font(.ui(16, .medium))
                            .foregroundColor(Theme.text)
                            .submitLabel(.done)
                            .onSubmit { store.setName(name) }
                            .padding(.horizontal, 15)
                            .frame(height: 46)
                    }

                    group(title: "Look and sound") { LookSettings() }

                    group(title: "Outside Orbit") {
                        Button {
                            Haptics.light()
                            showWidgets = true
                        } label: {
                            rowLabel("Widgets and Siri", icon: "square.grid.2x2", color: Theme.text)
                        }
                    }

                    syncGroup

                    group(title: "Calendars and reminders") { CalendarSettings() }.id("calendars")

                    geminiGroup

                    group(title: "Reminders") {
                        VStack(spacing: 0) {
                            toggleRow("Task reminders", isOn: Binding(
                                get: { store.settings.notifications },
                                set: { on in setNotifications(on) }
                            ))
                            divider
                            HStack {
                                Text("Remind me")
                                    .font(.ui(15.5))
                                    .foregroundColor(Theme.text)
                                Spacer()
                                Menu {
                                    ForEach(leadOptions, id: \.self) { m in
                                        Button(leadText(m)) { store.updateSettings { $0.leadMinutes = m } }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(leadText(store.settings.leadMinutes))
                                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold))
                                    }
                                    .font(.ui(15, .medium))
                                    .foregroundColor(Theme.hint)
                                }
                            }
                            .padding(.horizontal, 15)
                            .frame(height: 46)
                            if store.notificationStatus == .denied {
                                divider
                                Button {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                } label: {
                                    Text("Notifications are off for Orbit. Open iPhone Settings")
                                        .font(.ui(14, .medium))
                                        .foregroundColor(Theme.hint)
                                        .multilineTextAlignment(.leading)
                                        .padding(16)
                                }
                            }
                        }
                    }

                    group(title: "Feel") {
                        VStack(spacing: 0) {
                            toggleRow("Gentle streaks", isOn: Binding(
                                get: { store.settings.gentleStreaks },
                                set: { on in store.updateSettings { $0.gentleStreaks = on } }
                            ))
                            Text("One missed day won't break your streak. Life happens.")
                                .font(.ui(13))
                                .foregroundColor(Theme.tertiaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 12)
                            divider
                            toggleRow("Haptics", isOn: Binding(
                                get: { store.settings.haptics },
                                set: { on in store.updateSettings { $0.haptics = on } }
                            ))
                            divider
                            toggleRow("Show finished tasks", isOn: Binding(
                                get: { store.settings.showCompleted },
                                set: { on in store.updateSettings { $0.showCompleted = on } }
                            ))
                            divider
                            toggleRow("Group routines", isOn: Binding(
                                get: { store.settings.groupRoutines },
                                set: { on in store.updateSettings { $0.groupRoutines = on } }
                            ))
                            Text("Folds repeating tasks into morning, afternoon and night routines.")
                                .font(.ui(13))
                                .foregroundColor(Theme.tertiaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 12)
                        }
                    }

                    group(title: "Start over") {
                        VStack(spacing: 0) {
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.replayOnboarding() }
                            } label: {
                                rowLabel("Replay the intro", icon: "sparkles", color: Theme.text)
                            }
                            divider
                            Button {
                                confirmClearGame = true
                            } label: {
                                rowLabel("Clear points and planets", icon: "circle.dashed", color: Theme.danger)
                            }
                            divider
                            Button {
                                confirmReset = true
                            } label: {
                                rowLabel("Reset everything", icon: "trash", color: Theme.danger)
                            }
                        }
                    }

                    Text(cloud.isOn || gemini.isOn ? "Orbit 1.0" : "Orbit 1.0 · Everything stays on this iPhone.")
                        .font(.ui(12))
                        .foregroundColor(Theme.tertiaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 22)
            }
            .onAppear {
                guard Demo.name.hasPrefix("cal-") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo("calendars", anchor: .top) }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sheet.ignoresSafeArea())
        .modifier(SettingsFrame())
        .onAppear {
            name = store.userName
            store.refreshNotificationStatus()
            if Demo.name == "github-sync" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showGitHub = true }
            }
            if Demo.name == "widgets" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showWidgets = true }
            }
            if Demo.name == "settings-gemini-setup" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showGemini = true }
            }
        }
        .onDisappear {
            if name != store.userName { store.setName(name) }
        }
        .confirmationDialog("Reset everything?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Erase all tasks, lists and streaks", role: .destructive) {
                cloud.disconnect()
                gemini.turnOff()
                PhoneCalendars.shared.forgetEverything()
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.resetEverything() }
            }
        } message: {
            Text(cloud.isOn ? "This can't be undone. Sync turns off first, so the copy in \(cloud.folderName ?? "your sync folder") stays." : "This can't be undone.")
        }
        .confirmationDialog("Clear points and planets?", isPresented: $confirmClearGame, titleVisibility: .visible) {
            Button("Clear points, goals and planets", role: .destructive) {
                store.clearGame()
                Haptics.medium()
            }
        } message: {
            Text("Points, levels, goals, planets and what Claude wrote about them go away, on every device that syncs. Your tasks and lists stay.")
        }
        .confirmationDialog("Turn off sync?", isPresented: $confirmStopSync, titleVisibility: .visible) {
            Button("Turn off sync", role: .destructive) { cloud.disconnect() }
        } message: {
            Text("Your data stays on this device and in \(cloud.folderName ?? "the folder").")
        }
        .sheet(isPresented: $showGitHub) {
            GitHubSyncView(purpose: .setUp, initialRepo: cloud.kind == .gitHub ? (cloud.folderName ?? "") : "")
                .environmentObject(cloud)
        }
        .sheet(isPresented: $showGemini) { GeminiView() }
        .sheet(isPresented: $showWidgets) { WidgetsView().environmentObject(store) }
    }

    // MARK: Gemini

    private var geminiGroup: some View {
        group(title: "Planning help") {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Theme.hint)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gemini.isOn ? "Gemini is on" : "Plan with Gemini")
                            .font(.ui(15.5, .medium))
                            .foregroundColor(Theme.text)
                        Text(gemini.isOn ? "It plans your brain dumps, drafts goals and breaks tasks down. Only what you ask it about is sent to Google." : "Google's AI plans your brain dumps and breaks tasks into tiny steps, with your own free key.")
                            .font(.ui(13))
                            .foregroundColor(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                }
                .padding(15)
                divider
                Button {
                    Haptics.light()
                    showGemini = true
                } label: {
                    rowLabel(gemini.isOn ? "Change the key" : "Set up Gemini", icon: "key", color: gemini.isOn ? Theme.text : Theme.hint)
                }
                if gemini.isOn {
                    divider
                    toggleRow("Guess points for new tasks", isOn: Binding(
                        get: { store.settings.geminiPoints == "yes" },
                        set: { on in store.updateSettings { $0.geminiPoints = on ? "yes" : "no" } }
                    ))
                    Text("Sends Google the name and length of each new task that isn't on the price list, without asking each time. Claude checks the guesses later.")
                        .font(.ui(13))
                        .foregroundColor(Theme.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    divider
                    Button {
                        Haptics.light()
                        withAnimation(.easeInOut(duration: 0.2)) { gemini.turnOff() }
                    } label: {
                        rowLabel("Turn off and forget the key", icon: "xmark.circle", color: Theme.danger)
                    }
                }
            }
        }
    }

    // MARK: Sync

    private var syncGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            group(title: "Sync") {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: cloudSymbol)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(cloud.isFailed ? Theme.danger : Theme.hint)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(syncTitle)
                                .font(.ui(15.5, .medium))
                                .foregroundColor(Theme.text)
                            Text(cloud.statusText)
                                .font(.ui(13))
                                .foregroundColor(cloud.isFailed ? Theme.danger : Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if cloud.state == .syncing {
                            ProgressView().tint(Theme.text)
                        }
                    }
                    .padding(15)
                    divider
                    if let step = folderStep {
                        folderStepView(step)
                        divider
                    }
                    if cloud.isOn {
                        Button {
                            Haptics.light()
                            cloud.sync()
                        } label: {
                            rowLabel("Sync now", icon: "arrow.triangle.2.circlepath", color: Theme.text)
                        }
                        divider
                        if cloud.kind == .gitHub {
                            Button {
                                openGitHub()
                            } label: {
                                rowLabel("Change repository or token", icon: "key", color: Theme.text)
                            }
                        } else {
                            Button {
                                pickFolder()
                            } label: {
                                rowLabel("Use a different folder", icon: "folder", color: Theme.text)
                            }
                        }
                        divider
                        Button {
                            confirmStopSync = true
                        } label: {
                            rowLabel("Turn off sync", icon: "icloud.slash", color: Theme.danger)
                        }
                    } else {
                        Button {
                            openGitHub()
                        } label: {
                            rowLabel("Sync with GitHub", icon: "chevron.left.forwardslash.chevron.right", color: Theme.hint)
                        }
                        divider
                        Button {
                            pickFolder()
                        } label: {
                            rowLabel("Use a folder in Files", icon: "folder.badge.plus", color: Theme.text)
                        }
                    }
                }
            }
            Text(syncFootnote)
                .font(.ui(12.5))
                .foregroundColor(Theme.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private var syncTitle: String {
        guard cloud.isOn else { return "Sync your devices" }
        return cloud.kind == .gitHub ? "GitHub sync is on" : "Folder sync is on"
    }

    private var syncFootnote: String {
        switch cloud.kind {
        case .gitHub?:
            return "Set up the same repository on your other devices. Every save is a commit in \(cloud.folderName ?? "the repository"), so you can look back on GitHub."
        case .folder?:
            return "Pick the same folder on your other devices. Changes from every device merge together."
        case nil:
            return "Use a private GitHub repository, which works however Orbit was installed, or a folder in iCloud Drive. Then set up the same one on your other devices."
        }
    }

    private func openGitHub() {
        Haptics.light()
        checkToken = UUID()
        folderStep = nil
        showGitHub = true
    }

    private var cloudSymbol: String {
        switch cloud.state {
        case .off: return "icloud"
        case .idle: return "checkmark.icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .failed: return "exclamationmark.icloud"
        }
    }

    private func relativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func pickFolder() {
        Haptics.light()
        FolderPicker.shared.present { url in
            guard let url = url else { return }
            handlePickedFolder(url)
        }
    }

    private func handlePickedFolder(_ url: URL) {
        let token = UUID()
        checkToken = token
        withAnimation(.easeInOut(duration: 0.2)) { folderStep = .checking(url.lastPathComponent) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
            guard checkToken == token, case .checking? = folderStep else { return }
            folderStep = .failed("iCloud Drive is still getting that folder ready. Open the Files app, check that the folder shows its files, then try again.")
        }
        cloud.inspect(url) { inspected in
            guard checkToken == token else { return }
            switch inspected {
            case .failure(let error):
                folderStep = .failed(SyncEngine.describe(error))
            case .success(.none):
                folderStep = nil
                cloud.connect(url, choice: .keepThisDevice, remote: nil)
                Haptics.success()
            case .success(.some(let snapshot)):
                withAnimation(.easeInOut(duration: 0.2)) { folderStep = .found(PendingFolder(url: url, snapshot: snapshot)) }
            }
        }
    }

    private func start(_ folder: PendingFolder, _ choice: SyncEngine.StartChoice) {
        checkToken = UUID()
        folderStep = nil
        cloud.connect(folder.url, choice: choice, remote: folder.snapshot)
        Haptics.success()
    }

    @ViewBuilder
    private func folderStepView(_ step: FolderStep) -> some View {
        switch step {
        case .checking(let name):
            HStack(spacing: 12) {
                ProgressView().tint(Theme.text)
                Text("Checking \(name)…")
                    .font(.ui(14.5))
                    .foregroundColor(Theme.secondaryText)
                Spacer(minLength: 0)
            }
            .padding(15)
        case .found(let folder):
            VStack(alignment: .leading, spacing: 10) {
                Text("This folder already has Orbit data")
                    .font(.ui(15.5, .semibold))
                    .foregroundColor(Theme.text)
                Text("Saved from \(folder.snapshot.deviceName) \(relativeDate(folder.snapshot.updatedAt)) with \(folder.snapshot.data.tasks.count) tasks. New device? Use the folder's copy.")
                    .font(.ui(13))
                    .foregroundColor(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                choiceButton("Use the folder's copy", primary: true) { start(folder, .useFolderCopy) }
                choiceButton("Merge both") { start(folder, .mergeBoth) }
                choiceButton("Keep only this device's data", destructive: true) { start(folder, .keepThisDevice) }
                Button {
                    checkToken = UUID()
                    folderStep = nil
                } label: {
                    Text("Cancel")
                        .font(.ui(14, .medium))
                        .foregroundColor(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(15)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Text(message)
                    .font(.ui(13.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    choiceButton("Try another folder") { pickFolder() }
                    choiceButton("OK") { folderStep = nil }
                }
            }
            .padding(15)
        }
    }

    private func choiceButton(_ title: String, primary: Bool = false, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.ui(15, .semibold))
                .foregroundColor(primary ? .white : destructive ? Theme.danger : Theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(primary ? Theme.button : Theme.elevated))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(primary ? Theme.buttonBorder : Theme.elevatedBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.chipBorder)
            .frame(height: 1)
            .padding(.leading, 16)
    }

    private func group<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: title)
            content()
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 15)
        .frame(height: 46)
    }

    private func rowLabel(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14.5, weight: .semibold))
            Text(title).font(.ui(15.5, .medium))
            Spacer()
        }
        .foregroundColor(color)
        .padding(.horizontal, 15)
        .frame(height: 46)
        .contentShape(Rectangle())
    }

    private func leadText(_ minutes: Int) -> String {
        minutes == 0 ? "At start time" : "\(minutes) min before"
    }

    private func setNotifications(_ on: Bool) {
        if on {
            NotificationManager.shared.requestPermission { granted in
                store.updateSettings { $0.notifications = granted }
                store.refreshNotificationStatus()
                if !granted, let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } else {
            store.updateSettings { $0.notifications = false }
        }
    }
}

/// A page with its name beside the back button, or a sheet.
private struct SettingsFrame: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), NativeBar.isOn {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Text("Settings")
                            .font(AppFont.display(23))
                            .foregroundColor(Theme.text)
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        } else {
            content
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.sheet)
        }
    }
}
