import SwiftUI

/// Street Park tokens for the watch. The watch is always dark, so there are no adaptive colours.
enum WatchTheme {
    /// Same value as `ParkTheme.lime`.
    static let lime = Color(red: 0xC8 / 255, green: 0xF0 / 255, blue: 0x31 / 255)
    /// Same value as `ParkTheme.ink`.
    static let ink = Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x14 / 255)
    /// Same value as `ParkTheme.chalk`.
    static let chalk = Color(red: 0xE9 / 255, green: 0xE7 / 255, blue: 0xE1 / 255)
    /// Dark-mode secondary text of the phone.
    static let secondaryText = Color(red: 0xA9 / 255, green: 0xAE / 255, blue: 0xB3 / 255)
    /// Dark-mode surface of the phone.
    static let surface = Color(red: 0x1E / 255, green: 0x1F / 255, blue: 0x20 / 255)

    /// Anton, for numbers.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        Font.custom("Anton-Regular", size: size, relativeTo: style)
    }

    /// Archivo, for labels.
    static func label(_ size: CGFloat, semibold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        Font.custom(semibold ? "Archivo-SemiBold" : "Archivo-Medium", size: size, relativeTo: style)
    }
}
