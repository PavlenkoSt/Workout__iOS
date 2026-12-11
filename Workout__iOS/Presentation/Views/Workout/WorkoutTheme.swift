//
//  WorkoutTheme.swift
//  Workout__iOS
//

import SwiftUI

/// Palette and type for the full-screen workout only.
/// Black field, white interface, one accent for the current rung/state.
enum WorkoutTheme {
    static let background = Color(red: 0, green: 0, blue: 0)
    static let ink = Color(red: 1, green: 1, blue: 1)
    /// #FF3B5C. Text placed on the accent must be black.
    static let accent = Color(red: 1, green: 0x3B / 255, blue: 0x5C / 255)
    static let onAccent = background
    /// Secondary text: white at 64% on black is about 7.9:1.
    static let muted = ink.opacity(0.64)
    static let pending = ink.opacity(0.25)
    static let track = ink.opacity(0.15)
    static let control = ink.opacity(0.12)

    /// Condensed, heavy, tabular numerals for glanceable values.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.compressed).monospacedDigit()
    }

    // Labels use text styles so they follow Dynamic Type.
    static let title = Font.largeTitle.weight(.bold)          // 34 pt at default size
    static let label = Font.subheadline.weight(.semibold)     // 15 pt
    static let railLabel = Font.caption2.weight(.semibold)    // 11 pt
    static let button = Font.title3.weight(.bold)             // 20 pt

    static let grid: CGFloat = 8
    static let margin: CGFloat = 16
    static let minTap: CGFloat = 44
}

extension Int {
    /// Formats seconds as "m:ss".
    var minutesSeconds: String {
        let value = Swift.max(self, 0)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
