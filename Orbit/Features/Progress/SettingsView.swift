import SwiftUI
import UIKit
import UserNotifications
import UniformTypeIdentifiers

struct PendingFolder: Identifiable {
    let id = UUID()
    let url: URL
    let envelope: SyncEnvelope
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var cloud: SyncEngine
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var confirmReset = false
    @State private var showFolderPicker = false
    @State private var pendingFolder: PendingFolder?
    @State private var confirmStopSync = false
    @State private var syncNotice: String?

    private let leadOptions = [0, 5, 10, 15, 30]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("Settings")
                        .font(AppFont.display(28))
                        .foregroundColor(.white)
                    Spacer()
                    CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
                }
                .padding(.top, 24)

                group(title: "You") {
                    TextField("", text: $name, prompt: Text("Your name").foregroundColor(Theme.tertiaryText))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                        .submitLabel(.done)
                        .onSubmit { store.setName(name) }
                        .padding(.horizontal, 15)
                        .frame(height: 46)
                }

                syncGroup

                group(title: "Reminders") {
                    VStack(spacing: 0) {
                        toggleRow("Task reminders", isOn: Binding(
                            get: { store.settings.notifications },
                            set: { on in setNotifications(on) }
                        ))
                        divider
                        HStack {
                            Text("Remind me")
                                .font(.system(size: 15.5))
                                .foregroundColor(.white)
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
                                .font(.system(size: 15, weight: .medium))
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
                                    .font(.system(size: 14, weight: .medium))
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
                            .font(.system(size: 13))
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
                    }
                }

                group(title: "Start over") {
                    VStack(spacing: 0) {
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.replayOnboarding() }
                        } label: {
                            rowLabel("Replay the intro", icon: "sparkles", color: .white)
                        }
                        divider
                        Button {
                            confirmReset = true
                        } label: {
                            rowLabel("Reset everything", icon: "trash", color: Theme.danger)
                        }
                    }
                }

                Text("Orbit 1.0 · Everything stays on this iPhone.")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.tertiaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .onAppear {
            name = store.userName
            store.refreshNotificationStatus()
        }
        .onDisappear {
            if name != store.userName { store.setName(name) }
        }
        .confirmationDialog("Reset everything?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Erase all tasks, lists and streaks", role: .destructive) {
                cloud.disconnect()
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.resetEverything() }
            }
        } message: {
            Text(cloud.isOn ? "This can't be undone. Sync turns off first, so the copy in your sync folder stays." : "This can't be undone.")
        }
        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [UTType.folder]) { result in
            handlePickedFolder(result)
        }
        .confirmationDialog("This folder already has Orbit data",
                            isPresented: Binding(get: { pendingFolder != nil }, set: { if !$0 { pendingFolder = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingFolder) { folder in
            Button("Use the folder's copy") { cloud.connect(folder.url, choice: .useFolderCopy, remote: folder.envelope) }
            Button("Merge both") { cloud.connect(folder.url, choice: .mergeBoth, remote: folder.envelope) }
            Button("Keep only this device's data", role: .destructive) { cloud.connect(folder.url, choice: .keepThisDevice, remote: folder.envelope) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in
            Text("Saved from \(folder.envelope.deviceName) \(relativeDate(folder.envelope.updatedAt)) with \(folder.envelope.data.tasks.count) tasks. New device? Use the folder's copy.")
        }
        .confirmationDialog("Turn off sync?", isPresented: $confirmStopSync, titleVisibility: .visible) {
            Button("Turn off sync", role: .destructive) { cloud.disconnect() }
        } message: {
            Text("Your data stays on this device and in the folder.")
        }
        .alert("Sync", isPresented: Binding(get: { syncNotice != nil }, set: { if !$0 { syncNotice = nil } })) {
            Button("OK", role: .cancel) { syncNotice = nil }
        } message: {
            Text(syncNotice ?? "")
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
                            Text(cloud.isOn ? "iCloud Drive sync is on" : "Sync with iCloud Drive")
                                .font(.system(size: 15.5, weight: .medium))
                                .foregroundColor(.white)
                            Text(cloud.statusText)
                                .font(.system(size: 13))
                                .foregroundColor(cloud.isFailed ? Theme.danger : Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if cloud.state == .syncing {
                            ProgressView().tint(.white)
                        }
                    }
                    .padding(15)
                    divider
                    if cloud.isOn {
                        Button {
                            Haptics.light()
                            cloud.sync()
                        } label: {
                            rowLabel("Sync now", icon: "arrow.triangle.2.circlepath", color: .white)
                        }
                        divider
                        Button {
                            showFolderPicker = true
                        } label: {
                            rowLabel("Use a different folder", icon: "folder", color: .white)
                        }
                        divider
                        Button {
                            confirmStopSync = true
                        } label: {
                            rowLabel("Turn off sync", icon: "icloud.slash", color: Theme.danger)
                        }
                    } else {
                        Button {
                            showFolderPicker = true
                        } label: {
                            rowLabel("Choose a folder", icon: "folder.badge.plus", color: Theme.hint)
                        }
                    }
                }
            }
            Text("Pick a folder in iCloud Drive, like iCloud Drive › Orbit, then pick the same folder on your other devices. Changes from every device merge together.")
                .font(.system(size: 12.5))
                .foregroundColor(Theme.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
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

    private func handlePickedFolder(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            syncNotice = error.localizedDescription
        case .success(let url):
            cloud.inspect(url) { inspected in
                switch inspected {
                case .failure:
                    syncNotice = "Orbit couldn't read that folder. Try another one."
                case .success(.none):
                    cloud.connect(url, choice: .keepThisDevice, remote: nil)
                    Haptics.success()
                case .success(.some(let envelope)):
                    pendingFolder = PendingFolder(url: url, envelope: envelope)
                }
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color(hex: 0x262628))
            .frame(height: 1)
            .padding(.leading, 16)
    }

    private func group<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: title)
            content()
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 15.5))
                .foregroundColor(.white)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 15)
        .frame(height: 46)
    }

    private func rowLabel(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14.5, weight: .semibold))
            Text(title).font(.system(size: 15.5, weight: .medium))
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
