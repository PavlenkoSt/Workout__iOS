import SwiftUI
import UIKit

enum ParkWeight {
    case regular, medium, semibold, bold

    var fontName: String {
        switch self {
        case .regular: return "Archivo-Regular"
        case .medium: return "Archivo-Medium"
        case .semibold: return "Archivo-SemiBold"
        case .bold: return "Archivo-Bold"
        }
    }
}

/// Street Park design tokens: colours, fonts and spacing.
enum ParkTheme {
    // MARK: Fixed colours
    static let ink = Color(hex: 0x141414)
    static let chalk = Color(hex: 0xE9E7E1)
    static let rubber = Color(hex: 0x141414)
    static let steel = Color(hex: 0x8A9096)
    static let lime = Color(hex: 0xC8F031)
    static let orange = Color(hex: 0xFF6A2B)
    private static let steelDarkHex: UInt32 = 0x4D5359
    static let steelDark = Color(hex: steelDarkHex)
    static let parkGreen = Color(hex: 0x2A8654)

    // MARK: Adaptive planning colours
    static let ground = adaptive(light: 0xEEF0F1, dark: 0x141414)
    static let surface = adaptive(light: 0xFFFFFF, dark: 0x1E1F20)
    static let text = adaptive(light: 0x141414, dark: 0xE9E7E1)
    static let secondaryText = adaptive(light: steelDarkHex, dark: 0xA9AEB3)
    /// Fill of primary controls on planning screens (Start workout, selected day, add button):
    /// ink in light, chalk in dark.
    static let inverse = adaptive(light: 0x141414, dark: 0xE9E7E1)
    /// Text on `inverse`: chalk in light, ink in dark.
    static let onInverse = adaptive(light: 0xE9E7E1, dark: 0x141414)
    /// Accent mark on `inverse` (play glyph, plus, selected-day underline): lime in light, ink in dark,
    /// because lime on chalk has almost no contrast.
    static let inverseAccent = adaptive(light: 0xC8F031, dark: 0x141414)
    /// Speckle colour of the planning ground: ink at 8% in light, chalk at 12% in dark.
    /// `SpeckleGround` draws each speck at 25–75% of this, so the aggregate stays at about 2–9%:
    /// barely visible behind planning text.
    static let speck = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xE9E7E1).withAlphaComponent(0.12)
            : UIColor(hex: 0x141414).withAlphaComponent(0.08)
    })
    static let rule = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: 0xE9E7E1).withAlphaComponent(0.18)
            : UIColor(hex: 0x8A9096).withAlphaComponent(0.35)
    })

    // MARK: Fonts (scale with Dynamic Type)
    static func display(_ size: CGFloat, relativeTo: Font.TextStyle = .largeTitle) -> Font {
        Font.custom("Anton-Regular", size: size, relativeTo: relativeTo)
    }

    /// Anton at a size computed from the space it fills (the workout hero number). It does not
    /// follow Dynamic Type, because the container already decides the size. Use `display` for text.
    static func displayFitted(_ size: CGFloat) -> Font {
        Font.custom("Anton-Regular", fixedSize: size)
    }

    /// Anton glyph metrics as a share of the point size: digits sit on the baseline and are 0.86 em tall.
    static let antonAscent: CGFloat = 1.176
    static let antonDescent: CGFloat = 0.329
    static let antonDigitHeight: CGFloat = 0.86
    static let antonDigitWidth: CGFloat = 0.494

    static func label(_ style: Font.TextStyle, weight: ParkWeight = .regular) -> Font {
        Font.custom(weight.fontName, size: defaultSize(for: style), relativeTo: style)
    }

    private static func defaultSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }

    // MARK: Spacing
    static let grid: CGFloat = 8
    static let margin: CGFloat = 16
    static let minTap: CGFloat = 44
    /// Diameter of the round add button (`FloatingBtn`) on list screens.
    static let floatingButtonSize: CGFloat = 60
    /// Bottom content margin of a list under the floating add button and the Pro chip:
    /// button, its padding, and one grid step, so the last row scrolls clear of both.
    static let floatingClearance: CGFloat = floatingButtonSize + margin + grid
    /// Widest planning column (iPad Home): week strip, title, Start workout and plan.
    static let columnWidth: CGFloat = 680

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(UIColor(hex: hex))
    }
}
