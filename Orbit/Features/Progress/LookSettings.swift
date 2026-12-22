import SwiftUI
import UIKit

/// Settings › Look and sound.
struct LookSettings: View {
    @EnvironmentObject var store: AppStore
    @State private var icon = AppIconChoice.current

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            choices("Appearance", LookTheme.allCases.map { ($0.rawValue, $0.title, Font.ui(14, .semibold)) }, selected: store.settings.theme) { id in
                store.updateSettings { $0.theme = id }
            }
            VStack(alignment: .leading, spacing: 8) {
                choices("Font", FontChoice.allCases.map { ($0.rawValue, $0.title, $0.sample(14)) }, selected: store.settings.font) { id in
                    store.updateSettings { $0.font = id }
                }
                Text("Lexend and OpenDyslexic are made to be easier to read.")
                    .font(.ui(13))
                    .foregroundColor(Theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            choices("When you finish something", DoneSound.allCases.map { ($0.rawValue, $0.title, Font.ui(14, .semibold)) }, selected: store.settings.doneSound) { id in
                store.updateSettings { $0.doneSound = id }
                DoneSound(rawValue: id)?.play()
            }
            if UIApplication.shared.supportsAlternateIcons { icons }
        }
        .padding(16)
    }

    private func choices(_ title: String, _ options: [(id: String, title: String, font: Font)], selected: String, onPick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
            HStack(spacing: 7) {
                ForEach(options, id: \.id) { option in
                    Button {
                        Haptics.selection()
                        onPick(option.id)
                    } label: {
                        Text(option.title)
                            .font(option.font)
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(Capsule().fill(option.id == selected ? Theme.chipSelected : Theme.menuPill))
                            .overlay(Capsule().stroke(option.id == selected ? Theme.hint : Color.clear, lineWidth: 1.3))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(option.id == selected ? .isSelected : [])
                }
            }
        }
    }

    private var icons: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("App icon")
                .font(.ui(15.5))
                .foregroundColor(Theme.text)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                ForEach(AppIconChoice.all) { choice in
                    Button {
                        Haptics.selection()
                        UIApplication.shared.setAlternateIconName(choice.asset) { error in
                            DispatchQueue.main.async { icon = error == nil ? choice : AppIconChoice.current }
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Image("preview-\(choice.id)")
                                .resizable()
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .padding(3)
                                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(icon == choice ? Theme.hint : Color.clear, lineWidth: 2))
                            Text(choice.title)
                                .font(.ui(10.5, icon == choice ? .semibold : .regular))
                                .foregroundColor(icon == choice ? Theme.text : Theme.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(icon == choice ? .isSelected : [])
                }
            }
        }
    }
}
