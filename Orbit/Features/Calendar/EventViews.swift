import SwiftUI

/// A calendar event among the tasks: flat, with its calendar's colour down the side, so it reads as "there" and not "to do".
struct EventCard: View {
    let event: DayEvent
    let day: Date
    var compact = false
    var onTask: (PlanTask) -> Void

    private var color: Color { Color(hex: UInt32(event.event.color)) }
    private var isOver: Bool { !event.allDay && Day.isToday(day) && event.startMinute + event.minutes <= Day.minuteOfDay(Date()) }

    var body: some View {
        Menu {
            Section([event.event.calendar, event.event.place ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")) {
                Button {
                    Haptics.success()
                    PhoneCalendars.shared.hide(event.event)
                    onTask(event.task(on: day))
                } label: { Label("Make it a task", systemImage: "plus.circle") }
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { PhoneCalendars.shared.hide(event.event) }
                } label: { Label("Hide it from Orbit", systemImage: "eye.slash") }
            }
        } label: {
            HStack(spacing: 0) {
                Rectangle().fill(color).frame(width: 4)
                if compact {
                    Text(event.event.title)
                        .font(.ui(14, .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .padding(.leading, 10)
                    Spacer(minLength: 8)
                    Text(event.allDay ? "All day" : Day.timeString(event.startMinute))
                        .font(.ui(12))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.trailing, 12)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.event.title)
                            .font(.ui(15, .semibold))
                            .foregroundColor(Theme.text)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Text([event.time, event.event.place ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.ui(12.5))
                            .foregroundColor(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    .padding(.leading, 12)
                    .padding(.vertical, 8)
                    Spacer(minLength: 8)
                    Image(systemName: "calendar")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.trailing, 16)
                }
            }
            .frame(minHeight: compact ? 34 : 48)
            .background(Rectangle().fill(color.opacity(0.16)))
            .clipShape(RoundedRectangle(cornerRadius: compact ? 9 : 12, style: .continuous))
            .opacity(isOver ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(event.event.title), \(event.time), calendar event")
    }
}
