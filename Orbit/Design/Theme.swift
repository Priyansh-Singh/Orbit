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

    /// Linear blend toward another color (amount 0…1).
    func mixed(with other: Color, amount: CGFloat) -> Color {
        let a = UIColor(self)
        let b = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, amount))
        return Color(.sRGB,
                     red: Double(r1 + (r2 - r1) * t),
                     green: Double(g1 + (g2 - g1) * t),
                     blue: Double(b1 + (b2 - b1) * t),
                     opacity: Double(a1 + (a2 - a1) * t))
    }

    /// The dimmed look used for finished tasks.
    var muted: Color { mixed(with: .black, amount: 0.5) }
}

enum Theme {
    static let background = Color(hex: 0x050505)
    static let card = Color(hex: 0x141414)
    static let cardBorder = Color(hex: 0x232325)
    static let chip = Color(hex: 0x161616)
    static let chipBorder = Color(hex: 0x262628)
    static let chipSelected = Color(hex: 0x342A5A)
    static let elevated = Color(hex: 0x1C1C1E)
    static let elevatedBorder = Color(hex: 0x2C2C2E)
    static let sheet = Color(hex: 0x0F0F11)
    static let menuCard = Color(hex: 0x1B1B1E)
    static let menuPill = Color(hex: 0x2A2A2E)
    static let secondaryText = Color(hex: 0x9A9AA0)
    static let tertiaryText = Color(hex: 0x6C6C72)
    static let hint = Color(hex: 0x9D8CF5)
    static let accent = Color(hex: 0x8C7BEB)
    static let arc = Color(hex: 0x9B88F6)
    static let button = Color(hex: 0x3E3658)
    static let buttonBorder = Color(hex: 0x5B5182)
    static let disabledButton = Color(hex: 0x8A8680)
    static let disabledText = Color(hex: 0xB3AFA9)
    static let dashed = Color(hex: 0x3A3A3D)
    static let purpleTop = Color(hex: 0x45335F)
    static let navyTop = Color(hex: 0x2B3152)
    static let silverTop = Color(hex: 0x6F6B74)
    static let plumTop = Color(hex: 0x3B2A52)
    static let danger = Color(hex: 0xE5747F)
    static let leftover = Color(hex: 0x1D1A28)
}

enum AppFont {
    static let displayName = "OrbitSerifDisplay-Regular"
    static let textName = "OrbitSerifText-Regular"
    static let boldName = "OrbitSerifDisplay-Bold"
    private static let hasDisplay = UIFont(name: displayName, size: 12) != nil
    private static let hasText = UIFont(name: textName, size: 12) != nil
    private static let hasBold = UIFont(name: boldName, size: 12) != nil

    /// Heavy serif for big counters (streak, completed).
    static func number(_ size: CGFloat) -> Font {
        hasBold ? Font.custom(boldName, fixedSize: size) : Font.system(size: size, weight: .bold, design: .serif)
    }

    /// Big, soft serif used for headings.
    static func display(_ size: CGFloat) -> Font {
        hasDisplay ? Font.custom(displayName, fixedSize: size) : Font.system(size: size, weight: .regular, design: .serif)
    }

    /// Serif for smaller labels (milestone names, card titles).
    static func serif(_ size: CGFloat) -> Font {
        hasText ? Font.custom(textName, fixedSize: size) : Font.system(size: size, weight: .medium, design: .serif)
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
    static func top(_ tint: Color) -> Color { tint.mixed(with: Color(hex: 0x121116), amount: 0.34) }

    var body: some View {
        ZStack {
            tint.mixed(with: Theme.background, amount: 0.91)
            LinearGradient(stops: [
                Gradient.Stop(color: MilestoneBackground.top(tint), location: 0),
                Gradient.Stop(color: tint.mixed(with: Color(hex: 0x0B0A0D), amount: 0.68), location: 0.34),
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
        case .anytime: return Color(hex: 0x1F1F22)
        case .morning: return Color(hex: 0x9B936B)
        case .afternoon: return Color(hex: 0x553E4F)
        case .evening: return Color(hex: 0x2C2A44)
        }
    }
}

extension Priority {
    var pillColor: Color {
        switch self {
        case .high: return Color(hex: 0x7D4B56)
        case .medium: return Color(hex: 0x5F5A37)
        case .low: return Color(hex: 0x3F505B)
        case .none: return Color(hex: 0x1C1C1E)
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
