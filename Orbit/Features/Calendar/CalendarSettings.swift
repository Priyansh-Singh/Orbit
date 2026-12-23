import SwiftUI
import UIKit

/// Settings › Calendars: which calendars show in the plan, and bringing in Apple's reminders.
struct CalendarSettings: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var phone = PhoneCalendars.shared
    @State private var refused = false
    @State private var showReminders = false

    var body: some View {
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { phone.isOn }, set: { turn($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show my calendars")
                        .font(.ui(15.5))
                        .foregroundColor(Theme.text)
                    Text("iCloud, Google, Outlook and any other calendar on this iPhone. Orbit only reads them.")
                        .font(.ui(13))
                        .foregroundColor(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Theme.accent)
            .padding(15)
            if refused {
                line
                openSettings("Orbit isn't allowed to see your calendars. Open iPhone Settings")
            }
            if phone.isOn {
                ForEach(phone.calendars) { calendar in
                    line
                    Toggle(isOn: Binding(get: { !phone.hidden.contains(calendar.id) }, set: { on in
                        Haptics.selection()
                        phone.show(calendar, on)
                    })) {
                        HStack(spacing: 11) {
                            Circle().fill(Color(hex: UInt32(calendar.color))).frame(width: 11, height: 11)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(calendar.title)
                                    .font(.ui(15))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                if !calendar.account.isEmpty {
                                    Text(calendar.account)
                                        .font(.ui(12))
                                        .foregroundColor(Theme.tertiaryText)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .tint(Theme.accent)
                    .padding(.horizontal, 15)
                    .frame(minHeight: 50)
                }
                line
                Text("Google or Outlook missing? Add the account in iPhone Settings › Apps › Calendar › Calendar Accounts.")
                    .font(.ui(13))
                    .foregroundColor(Theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(15)
            }
            line
            Button {
                Haptics.light()
                showReminders = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "checklist").font(.system(size: 16, weight: .medium)).frame(width: 26)
                    Text("Bring in Apple Reminders").font(.ui(15.5))
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.tertiaryText)
                }
                .foregroundColor(Theme.text)
                .padding(.horizontal, 15)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showReminders) {
            RemindersSheet().environmentObject(store)
        }
        .onAppear {
            if Demo.name == "cal-reminders" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showReminders = true }
            }
        }
    }

    private var line: some View {
        Rectangle().fill(Theme.cardBorder).frame(height: 1).padding(.leading, 15)
    }

    private func openSettings(_ text: String) -> some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        } label: {
            Text(text)
                .font(.ui(14, .medium))
                .foregroundColor(Theme.hint)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(15)
        }
        .buttonStyle(.plain)
    }

    private func turn(_ on: Bool) {
        Haptics.light()
        guard on else {
            withAnimation(.easeInOut(duration: 0.2)) { phone.turnOff() }
            return
        }
        Task {
            let granted = await phone.turnOn()
            withAnimation(.easeInOut(duration: 0.2)) { refused = !granted }
        }
    }
}

/// Picks which of Apple's reminders to copy into Orbit.
struct RemindersSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var phone = PhoneCalendars.shared

    private enum Phase { case loading, refused, ready([PhoneReminder]) }
    @State private var phase = Phase.loading
    @State private var chosen: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Apple Reminders")
                    .font(AppFont.display(28))
                    .foregroundColor(Theme.text)
                Spacer()
                CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
            }
            .padding(.top, 24)
            .padding(.horizontal, 22)
            switch phase {
            case .loading:
                Spacer()
                ProgressView().tint(Theme.text)
                Spacer()
            case .refused:
                message("Orbit isn't allowed to see your reminders. You can change that in iPhone Settings › Orbit.")
            case .ready(let all):
                if all.isEmpty { message("Nothing left to do in Reminders.") } else { list(all) }
            }
        }
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .task {
            guard let found = await phone.reminders() else {
                phase = .refused
                return
            }
            chosen = Set(found.filter { !phone.isBroughtIn($0) }.map { $0.id })
            phase = .ready(found)
        }
    }

    private func message(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.ui(15.5))
                .foregroundColor(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func list(_ all: [PhoneReminder]) -> some View {
        let names = all.map { $0.list }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ones with a day go into your plan. The rest go onto a list with the same name. Your reminders stay as they are.")
                        .font(.ui(14))
                        .foregroundColor(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 6)
                    ForEach(names, id: \.self) { name in
                        FieldLabel(text: name).padding(.top, 8)
                        ForEach(all.filter { $0.list == name }) { row($0) }
                    }
                    Color.clear.frame(height: 16)
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
            }
            PrimaryButton(title: chosen.isEmpty ? "Pick some" : "Bring in \(chosen.count)", enabled: !chosen.isEmpty) {
                Haptics.success()
                phone.bringIn(all.filter { chosen.contains($0.id) }, into: store)
                dismiss()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)
        }
    }

    private func row(_ reminder: PhoneReminder) -> some View {
        let on = chosen.contains(reminder.id)
        return Button {
            Haptics.selection()
            if on { chosen.remove(reminder.id) } else { chosen.insert(reminder.id) }
        } label: {
            HStack(spacing: 11) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title)
                        .font(.ui(15, .semibold))
                        .foregroundColor(on ? Theme.text : Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                    if !detail(reminder).isEmpty {
                        Text(detail(reminder))
                            .font(.ui(12.5))
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                Spacer(minLength: 6)
                CheckCircle(status: on ? .done : nil, size: 20)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func detail(_ reminder: PhoneReminder) -> String {
        var parts: [String] = []
        if let task = reminder.task() {
            if task.isRepeating {
                parts.append("Repeats")
            } else if let day = task.date.flatMap({ Day.date(fromKey: $0) }) {
                parts.append(Day.shortTitle(day))
            }
            if let start = task.startMinute { parts.append(Day.timeString(start)) }
        }
        if phone.isBroughtIn(reminder) { parts.append("Already in Orbit") }
        return parts.joined(separator: " · ")
    }
}
