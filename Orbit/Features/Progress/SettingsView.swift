import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var confirmReset = false

    private let leadOptions = [0, 5, 10, 15, 30]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text("Settings")
                        .font(AppFont.display(36))
                        .foregroundColor(.white)
                    Spacer()
                    CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                }
                .padding(.top, 26)

                group(title: "You") {
                    TextField("", text: $name, prompt: Text("Your name").foregroundColor(Theme.tertiaryText))
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white)
                        .submitLabel(.done)
                        .onSubmit { store.setName(name) }
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                }

                group(title: "Reminders") {
                    VStack(spacing: 0) {
                        toggleRow("Task reminders", isOn: Binding(
                            get: { store.settings.notifications },
                            set: { on in setNotifications(on) }
                        ))
                        divider
                        HStack {
                            Text("Remind me")
                                .font(.system(size: 17))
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
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Theme.hint)
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        if store.notificationStatus == .denied {
                            divider
                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            } label: {
                                Text("Notifications are off for Orbit. Open iPhone Settings")
                                    .font(.system(size: 15, weight: .medium))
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
                            .font(.system(size: 14))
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
                    .font(.system(size: 13))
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
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.resetEverything() }
            }
        } message: {
            Text("This can't be undone.")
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
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 17))
                .foregroundColor(.white)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    private func rowLabel(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
            Text(title).font(.system(size: 17, weight: .medium))
            Spacer()
        }
        .foregroundColor(color)
        .padding(.horizontal, 16)
        .frame(height: 52)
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
