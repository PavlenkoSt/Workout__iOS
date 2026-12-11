import XCTest
import SwiftUI
import UIKit
@testable import Workout__iOS

final class ParkThemeTests: XCTestCase {
    private func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> String {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let ui = UIColor(color).resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    private func luminance(_ color: Color) -> Double {
        let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    private func contrast(_ a: Color, _ b: Color) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testAllParkFontsAreRegistered() {
        for name in ["Anton-Regular", "Archivo-Regular", "Archivo-Medium", "Archivo-SemiBold", "Archivo-Bold"] {
            XCTAssertNotNil(UIFont(name: name, size: 12), "Font \(name) is not registered")
        }
    }

    func testAdaptiveColoursDifferByAppearance() {
        XCTAssertEqual(hex(ParkTheme.ground, .light), "#EEF0F1")
        XCTAssertEqual(hex(ParkTheme.ground, .dark), "#141414")
        XCTAssertEqual(hex(ParkTheme.text, .light), "#141414")
        XCTAssertEqual(hex(ParkTheme.text, .dark), "#E9E7E1")
        XCTAssertEqual(hex(ParkTheme.surface, .light), "#FFFFFF")
        XCTAssertEqual(hex(ParkTheme.surface, .dark), "#1E1F20")
        XCTAssertEqual(hex(ParkTheme.secondaryText, .light), "#4D5359")
        XCTAssertEqual(hex(ParkTheme.secondaryText, .dark), "#A9AEB3")
    }

    func testTextOnLimeMeetsContrast() {
        XCTAssertGreaterThanOrEqual(contrast(ParkTheme.ink, ParkTheme.lime), 4.5)
        XCTAssertGreaterThanOrEqual(contrast(ParkTheme.ink, ParkTheme.orange), 4.5)
    }

    func testSecondaryTextMeetsContrastOnGround() {
        XCTAssertGreaterThanOrEqual(contrast(ParkTheme.secondaryText, ParkTheme.ground), 4.5)
    }
}
