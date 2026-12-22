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
        raw >= TaskColor.custom ? Color(hex: UInt32(raw & 0xFFFFFF)) : Pastel.of(raw).color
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
    static let background = Color(dark: 0x050505, light: 0xF3F0F9)
    static let card = Color(dark: 0x141414, light: 0xFFFFFF)
    static let cardBorder = Color(dark: 0x232325, light: 0xE3DDEE)
    static let chip = Color(dark: 0x161616, light: 0xFFFFFF)
    static let chipBorder = Color(dark: 0x262628, light: 0xD9D2E7)
    static let chipSelected = Color(dark: 0x342A5A, light: 0xDDD4FB)
    static let elevated = Color(dark: 0x1C1C1E, light: 0xFFFFFF)
    static let elevatedBorder = Color(dark: 0x2C2C2E, light: 0xD6CFE4)
    static let sheet = Color(dark: 0x0F0F11, light: 0xF4F1F9)
    static let bar = Color(dark: 0x1A1A1D, light: 0xFFFFFF)
    static let menuCard = Color(dark: 0x1B1B1E, light: 0xFFFFFF)
    static let menuPill = Color(dark: 0x2A2A2E, light: 0xEBE6F4)
    static let pillStrong = Color(dark: 0x3A3A40, light: 0xCFC6E2)
    static let soft = Color(dark: 0x1A1A1C, light: 0xE2DBF1)
    static let hover = Color(dark: 0x19191B, light: 0xF1EDF9)
    static let track = Color(dark: 0x2A2A2D, light: 0xDED7EC)
    /// Text on Orbit's own surfaces, and a big button that stands out from them.
    static let text = Color(dark: 0xFFFFFF, light: 0x1C1829)
    static let softText = Color(dark: 0xC9C9CF, light: 0x494259)
    static let secondaryText = Color(dark: 0x9A9AA0, light: 0x6B647C)
    static let tertiaryText = Color(dark: 0x6C6C72, light: 0x857D98)
    static let placeholder = Color(dark: 0x86868B, light: 0x857D98)
    static let inverse = Color(dark: 0xFBF9F7, light: 0x1F1A2E)
    static let onInverse = Color(dark: 0x000000, light: 0xFFFFFF)
    static let skipped = Color(dark: 0x5C5C61, light: 0xA49CB6)
    static let hint = Color(dark: 0x9D8CF5, light: 0x6A53D8)
    static let accent = Color(dark: 0x8C7BEB, light: 0x7C68E0)
    static let arc = Color(hex: 0x9B88F6)
    /// White text goes on this one in both modes.
    static let button = Color(dark: 0x3E3658, light: 0x6A53D8)
    static let buttonBorder = Color(dark: 0x5B5182, light: 0x5F49CB)
    static let disabledButton = Color(dark: 0x8A8680, light: 0xC9C2D8)
    static let disabledText = Color(dark: 0xB3AFA9, light: 0x8A829D)
    static let dashed = Color(dark: 0x3A3A3D, light: 0xC5BDD8)
    static let purpleTop = Color(dark: 0x45335F, light: 0xD5C9F5)
    static let navyTop = Color(dark: 0x2B3152, light: 0xC9D2F3)
    static let silverTop = Color(dark: 0x6F6B74, light: 0xD5D0DF)
    static let plumTop = Color(dark: 0x3B2A52, light: 0xDCCDF1)
    static let danger = Color(dark: 0xE5747F, light: 0xBB3344)
    static let leftover = Color(dark: 0x1D1A28, light: 0xEBE5FB)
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
    static var choice: FontChoice = .orbit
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

/// The Progress screen takes the colour of the furthest milestone reached, and fades to the next one when it unlocks.
struct MilestoneBackground: View {
    let tint: Color

    /// The colour right at the top, behind the status bar.
    static func top(_ tint: Color) -> Color { tint.mixed(with: Color(dark: 0x121116, light: 0xF1EDF9), amount: 0.34) }

    var body: some View {
        ZStack {
            tint.mixed(with: Theme.background, amount: 0.91)
            LinearGradient(stops: [
                Gradient.Stop(color: MilestoneBackground.top(tint), location: 0),
                Gradient.Stop(color: tint.mixed(with: Color(dark: 0x0B0A0D, light: 0xF1EDF9), amount: 0.68), location: 0.34),
                Gradient.Stop(color: tint.mixed(with: Theme.background, amount: 0.91), location: 0.8),
            ], startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                RadialGradient(colors: [tint.opacity(0.34), tint.opacity(0)], center: UnitPoint(x: 0.5, y: 0.21),
                               startRadius: 0, endRadius: max(1, geo.size.width * 0.62))
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1.4), value: tint)
    }
}

extension TimeOfDay {
    var pillColor: Color {
        switch self {
        case .anytime: return Color(dark: 0x1F1F22, light: 0x6F6883)
        case .morning: return Color(dark: 0x9B936B, light: 0xA48F49)
        case .afternoon: return Color(dark: 0x553E4F, light: 0x93627F)
        case .evening: return Color(dark: 0x2C2A44, light: 0x575098)
        }
    }
}

extension Priority {
    var pillColor: Color {
        switch self {
        case .high: return Color(dark: 0x7D4B56, light: 0xB25567)
        case .medium: return Color(dark: 0x5F5A37, light: 0x93863F)
        case .low: return Color(dark: 0x3F505B, light: 0x56788C)
        case .none: return Color(dark: 0x1C1C1E, light: 0x6F6883)
        }
    }
}

extension Pastel {
    var color: Color {
        switch self {
        case .lavender: return Color(hex: 0xBCB2E6)
        case .lime: return Color(hex: 0xEDF5A9)
        case .cream: return Color(hex: 0xF3EED3)
        case .rose: return Color(hex: 0xC86E80)
        case .periwinkle: return Color(hex: 0x9A8CF2)
        case .steel: return Color(hex: 0x5D8AAC)
        case .mint: return Color(hex: 0xA8D8CD)
        case .sky: return Color(hex: 0xD3E2F4)
        case .peach: return Color(hex: 0xF2C5A6)
        case .sage: return Color(hex: 0xD2DDB3)
        }
    }

    var uiColor: UIColor { UIColor(color) }
}
