import SwiftUI
import WidgetKit

/// Settings › Widgets and Siri: what they look like, and how to get them.
struct WidgetsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    private var entry: PlanWidgetEntry { PlanWidgetEntry(date: Date(), plan: WidgetBridge.snapshot(of: store, days: 1)) }
    private var look: WidgetLook { WidgetLook(theme: store.settings.theme, system: scheme) }

    var body: some View {
        let entry = entry
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Widgets and Siri")
                        .font(AppFont.display(28))
                        .foregroundColor(Theme.text)
                    Spacer()
                    CircleIconButton(systemName: "xmark", size: 36) { dismiss() }
                }
                .padding(.top, 24)

                HStack(spacing: 14) {
                    tile { NextWidgetView(entry: entry, family: .systemSmall, look: look) } back: { PlanBackdrop(look: look) }
                    tile { StreakWidgetView(entry: entry, family: .systemSmall) } back: { StreakBackdrop(plan: entry.plan) }
                }
                tile(ratio: 2.14) { TodayWidgetView(entry: entry, family: .systemMedium, look: look) } back: { PlanBackdrop(look: look) }

                section("On your Home Screen", "Hold an empty spot, tap Edit, then Add Widget, and search for Orbit. In the bigger one you can tick things off without opening Orbit.")
                section("On your Lock Screen", "Hold the Lock Screen, tap Customize, then the space under the clock. A running focus timer shows there by itself.")

                VStack(alignment: .leading, spacing: 10) {
                    Text("With Siri")
                        .font(.ui(15.5, .semibold))
                        .foregroundColor(Theme.text)
                    ForEach(["Add a task in Orbit", "What's next in Orbit?", "I'm done in Orbit", "Start a focus timer in Orbit", "Brain dump in Orbit"], id: \.self) { phrase in
                        HStack(spacing: 11) {
                            Image(systemName: "waveform").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.hint)
                            Text("“\(phrase)”")
                                .font(.ui(15))
                                .foregroundColor(Theme.softText)
                        }
                    }
                    Text("They're in the Shortcuts app too, for automations and the Action button.")
                        .font(.ui(13))
                        .foregroundColor(Theme.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card).shadow(color: Theme.lift, radius: 7, x: 0, y: 2))

                Text("No Orbit in the widget list? Then this copy was installed without its widgets. Some signing certificates leave them out.")
                    .font(.ui(13))
                    .foregroundColor(Theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 30)
            }
            .padding(.horizontal, 22)
        }
        .background(Theme.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
    }

    private func tile<Content: View, Back: View>(ratio: CGFloat = 1, @ViewBuilder _ content: () -> Content, @ViewBuilder back: () -> Back) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .aspectRatio(ratio, contentMode: .fit)
            .background(back())
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.cardBorder, lineWidth: 1))
            // A picture of a widget, not a widget.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.ui(15.5, .semibold))
                .foregroundColor(Theme.text)
            Text(text)
                .font(.ui(14))
                .foregroundColor(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
