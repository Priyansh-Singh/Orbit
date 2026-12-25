import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: opacity)
    }

    /// One colour for dark mode and one for light. It follows the screen it's on, so a night-sky screen stays dark in light mode.
    init(dark: UInt32, light: UInt32) {
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .light ? light : dark)) })
    }

    /// Linear blend toward another color (amount 0…1).
    func mixed(with other: Color, amount: CGFloat) -> Color {
        let a = UIColor(self), b = UIColor(other), t = max(0, min(1, amount))
        return Color(uiColor: UIColor { traits in
            var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
            var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
            _ = a.resolvedColor(with: traits).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            _ = b.resolvedColor(with: traits).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
            return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
        })
    }

    /// The dimmed look used for finished tasks.
    var muted: Color { mixed(with: Color(dark: 0x000000, light: 0xFFFFFF), amount: 0.5) }

    /// A task's colour: one of the pastels, or the one someone picked themselves.
    static func task(_ raw: Int) -> Color {
        Color(hex: UInt32(TaskColor.rgb(raw)))
    }

    /// The other way round, for the colour picker.
    var taskColor: Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let byte: (CGFloat) -> Int = { Int((max(0, min(1, $0)) * 255).rounded()) }
        return TaskColor.custom + byte(r) << 16 + byte(g) << 8 + byte(b)
    }
}

enum Theme {
    static let background = Color(dark: 0x050505, light: 0xFCFCFC)
    static let card = Color(dark: 0x141414, light: 0xFFFFFF)
    static let cardBorder = Color(dark: 0x232325, light: 0xEFEDF0)
    static let chip = Color(dark: 0x161616, light: 0xFFFFFF)
    static let chipBorder = Color(dark: 0x262628, light: 0xE6E3E8)
    static let chipSelected = Color(dark: 0x342A5A, light: 0xE4DCFE)
    static let elevated = Color(dark: 0x1C1C1E, light: 0xFFFFFF)
    static let elevatedBorder = Color(dark: 0x2C2C2E, light: 0xE5E2E7)
    static let sheet = Color(dark: 0x0F0F11, light: 0xF8F6F7)
    static let bar = Color(dark: 0x1A1A1D, light: 0xFFFFFF)
    static let menuCard = Color(dark: 0x1B1B1E, light: 0xFFFFFF)
    static let menuPill = Color(dark: 0x2A2A2E, light: 0xF1EFF1)
    static let pillStrong = Color(dark: 0x3A3A40, light: 0xDDD9E0)
    static let soft = Color(dark: 0x1A1A1C, light: 0xEFECEF)
    static let hover = Color(dark: 0x19191B, light: 0xF7F5F8)
    static let track = Color(dark: 0x2A2A2D, light: 0xE9E7E6)
    /// Text on Orbit's own surfaces, and a big button that stands out from them.
    static let text = Color(dark: 0xFFFFFF, light: 0x131215)
    static let softText = Color(dark: 0xC9C9CF, light: 0x454249)
    static let secondaryText = Color(dark: 0x9A9AA0, light: 0x6D6A73)
    static let tertiaryText = Color(dark: 0x6C6C72, light: 0x88858D)
    static let placeholder = Color(dark: 0x86868B, light: 0x88858D)
    static let inverse = Color(dark: 0xFBF9F7, light: 0xE1DBD7)
    static let onInverse = Color(dark: 0x000000, light: 0x111111)
    /// A finished tick, and anything else that should be as strong as text.
    static let ink = Color(dark: 0xFBF9F7, light: 0x17161A)
    static let onInk = Color(dark: 0x000000, light: 0xFFFFFF)
    /// Text on a section label: white on dark mode's deep colours, near-black on light mode's pastels.
    static let pillText = Color(dark: 0xFFFFFF, light: 0x17161A)
    static let skipped = Color(dark: 0x5C5C61, light: 0xAEABB3)
    static let hint = Color(dark: 0x9D8CF5, light: 0x6A53D8)
    static let accent = Color(dark: 0x8C7BEB, light: 0x7C68E0)
    static let arc = Color(dark: 0x9B88F6, light: 0x9579FD)
    /// White text goes on this one in both modes.
    static let button = Color(dark: 0x3E3658, light: 0x6A53D8)
    static let buttonBorder = Color(dark: 0x5B5182, light: 0x5F49CB)
    static let disabledButton = Color(dark: 0x8A8680, light: 0xE3E0E5)
    static let disabledText = Color(dark: 0xB3AFA9, light: 0x9A96A0)
    static let dashed = Color(dark: 0x3A3A3D, light: 0xDEDBE0)
    static let purpleTop = Color(dark: 0x45335F, light: 0xDDD3FF)
    static let navyTop = Color(dark: 0x2B3152, light: 0xD6DEFB)
    static let silverTop = Color(dark: 0x6F6B74, light: 0xE6E2E8)
    static let plumTop = Color(dark: 0x3B2A52, light: 0xE6DAFB)
    static let danger = Color(dark: 0xE5747F, light: 0xBB3344)
    /// Under a card in light mode, where white on near-white needs a little help. Nothing in dark mode.
    static let lift = Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? UIColor(red: 0.16, green: 0.13, blue: 0.24, alpha: 0.06) : UIColor.clear })
    static let leftover = Color(dark: 0x1D1A28, light: 0xF3EFFF)
}

/// The font for everything you read, picked in Settings. Two are made to be easier to read.
enum FontChoice: String, CaseIterable, Identifiable {
    case orbit, lexend, dyslexic
    var id: String { rawValue }

    var title: String {
        switch self {
        case .orbit: return "Orbit"
        case .lexend: return "Lexend"
        case .dyslexic: return "OpenDyslexic"
        }
    }

    fileprivate func font(_ size: CGFloat, bold: Bool) -> Font? {
        switch self {
        case .orbit: return nil
        case .lexend: return Font.custom(bold ? "Lexend-SemiBold" : "Lexend-Regular", fixedSize: size)
        // It's a wide font: a little smaller, it takes the room the others do.
        case .dyslexic: return Font.custom(bold ? "OpenDyslexic-Bold" : "OpenDyslexic-Regular", fixedSize: size * 0.86)
        }
    }

    /// What it looks like, for the button that picks it.
    func sample(_ size: CGFloat) -> Font { font(size, bold: false) ?? Font.system(size: size) }
}

extension Font {
    /// The font for text. Symbols and emoji keep the system's.
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let bold = weight == .semibold || weight == .bold || weight == .heavy || weight == .black
        return AppFont.choice.font(size, bold: bold) ?? Font.system(size: size, weight: weight)
    }
}

enum AppFont {
    /// Set from Settings. The app draws itself again when it changes.
    private(set) static var choice: FontChoice = .orbit
    static func use(_ name: String) { choice = FontChoice(rawValue: name) ?? .orbit }
    static let displayName = "OrbitSerifDisplay-Regular"
    static let textName = "OrbitSerifText-Regular"
    static let boldName = "OrbitSerifDisplay-Bold"
    private static let hasDisplay = UIFont(name: displayName, size: 12) != nil
    private static let hasText = UIFont(name: textName, size: 12) != nil
    private static let hasBold = UIFont(name: boldName, size: 12) != nil

    /// Heavy serif for big counters (streak, completed).
    static func number(_ size: CGFloat) -> Font {
        if let font = choice.font(size * 0.9, bold: true) { return font }
        return hasBold ? Font.custom(boldName, fixedSize: size) : Font.system(size: size, weight: .bold, design: .serif)
    }

    /// Big, soft serif used for headings.
    static func display(_ size: CGFloat) -> Font {
        if let font = choice.font(size * 0.9, bold: false) { return font }
        return hasDisplay ? Font.custom(displayName, fixedSize: size) : Font.system(size: size, weight: .regular, design: .serif)
    }

    /// Serif for smaller labels (milestone names, card titles).
    static func serif(_ size: CGFloat) -> Font {
        if let font = choice.font(size * 0.92, bold: false) { return font }
        return hasText ? Font.custom(textName, fixedSize: size) : Font.system(size: size, weight: .medium, design: .serif)
    }
}

/// Black screen with the soft colored glow at the top.
struct ScreenBackground: View {
    var top: Color = Theme.purpleTop
    var reach: CGFloat = 0.42

    var body: some View {
        ZStack {
            Theme.background
            LinearGradient(stops: [
                Gradient.Stop(color: top, location: 0),
                Gradient.Stop(color: top.opacity(0.45), location: reach * 0.5),
                Gradient.Stop(color: top.opacity(0), location: reach),
            ], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

/// Progress glows at the top in the colour of the furthest milestone reached, and fades to the next one when it unlocks.
/// Like a light behind the milestones: strongest in the middle, gone by a third of the way down. On black even a faint glow
/// shows, so it fades sooner there to look as short as on white.
struct MilestoneBackground: View {
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    private static let day: [(at: CGFloat, strength: Double)] = [(0, 1), (0.17, 0.88), (0.37, 0.62), (0.67, 0.27), (0.85, 0.11), (1, 0)]
    private static let night: [(at: CGFloat, strength: Double)] = [(0, 1), (0.17, 0.8), (0.37, 0.48), (0.6, 0.2), (0.8, 0.06), (1, 0)]

    var body: some View {
        let light = scheme == .light
        let fade = light ? MilestoneBackground.day : MilestoneBackground.night
        let reach: CGFloat = light ? 330 : 250
        return ZStack(alignment: .top) {
            Theme.background
            Rectangle()
                .fill(RadialGradient(stops: fade.map { Gradient.Stop(color: tint.opacity($0.strength), location: $0.at) },
                                     center: .top, startRadius: 0, endRadius: reach))
                .frame(height: reach)
                .scaleEffect(x: 1.35, y: 1, anchor: .top)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1.4), value: tint)
    }
}

extension TimeOfDay {
    var pillColor: Color {
        switch self {
        case .anytime: return Color(dark: 0x1F1F22, light: 0xF4F2F3)
        case .morning: return Color(dark: 0x9B936B, light: 0xFEEEE8)
        case .afternoon: return Color(dark: 0x553E4F, light: 0xE9EDFE)
        case .evening: return Color(dark: 0x2C2A44, light: 0xE9E2FF)
        }
    }
}

extension Priority {
    var pillColor: Color {
        switch self {
        case .high: return Color(dark: 0x7D4B56, light: 0xFBE8E9)
        case .medium: return Color(dark: 0x5F5A37, light: 0xFAEBDD)
        case .low: return Color(dark: 0x3F505B, light: 0xE2E6F5)
        case .none: return Color(dark: 0x1C1C1E, light: 0xF4F2F3)
        }
    }
}

extension Pastel {
    var color: Color { Color(hex: UInt32(rgb)) }

    var uiColor: UIColor { UIColor(color) }
}
