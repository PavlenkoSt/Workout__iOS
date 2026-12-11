import XCTest
import SwiftUI
import SwiftData
import UIKit
@testable import Workout__iOS

@MainActor
final class StationTests: XCTestCase {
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

    func testSessionsAreSteelOthersCycle() throws {
        let c = try TestModelContainer.make()
        let ctx = c.mainContext
        defer { withExtendedLifetime(c) {} }
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        let specs: [(String, ExerciseType)] = [
            ("Warm-up", .warmup), ("Pull-ups", .dynamic), ("Dips", .dynamic),
            ("Hand balance", .handBalanceSession), ("Squats", .dynamic), ("Push-ups", .dynamic)
        ]
        let exercises = specs.enumerated().map { i, s -> TrainingExercise in
            let ex = TrainingExercise(name: s.0, order: i, sets: 3, reps: 10, rest: 60,
                                      setsDone: 0, trainingDay: day, type: s.1)
            ctx.insert(ex)
            return ex
        }
        let cards = WorkoutCard.makeCards(from: exercises)
        XCTAssertEqual(cards.count, 6)
        let colors = Stations.colors(for: cards)
        XCTAssertEqual(cards.map { colors[$0.id] }, [.steel, .lime, .orange, .steel, .green, .lime])
    }

    func testPictogramKeywords() {
        let table: [(String, ExerciseType, Pictogram)] = [
            ("Weighted Pull-Ups", .dynamic, .pullUp),
            ("Chin-ups", .dynamic, .pullUp),
            ("Dips", .dynamic, .dip),
            ("Push-ups", .dynamic, .pushUp),
            ("Press-up", .dynamic, .pushUp),
            ("Pistol Squat", .dynamic, .squat),
            ("Walking lunges", .dynamic, .squat),
            ("Handstand", .staticType, .handstand),
            ("Plank", .staticType, .hold),
            ("L-sit", .staticType, .hold),
            ("Dead hang", .staticType, .hold),
            ("Hamstring stretch", .dynamic, .stretch),
            ("Hip Mobility", .dynamic, .stretch),
            ("Anything", .warmup, .warmup),
            ("Anything", .flexibilitySession, .stretch),
            ("Anything", .handBalanceSession, .handstand),
            ("Wall sit", .staticType, .hold),
            ("Muscle-up", .dynamic, .generic),
            ("Подтягивания", .dynamic, .generic),
            ("PULL-UPS", .ladder, .pullUp),
            ("Pu\u{0301}ll ups", .dynamic, .pullUp)
        ]
        for (name, type, expected) in table {
            XCTAssertEqual(Pictogram.forExercise(name: name, type: type), expected, name)
        }
        XCTAssertEqual(Pictogram.pullUp.assetName, "pictogram.pullUp")
    }

    func testOnFillContrast() {
        for station in StationColor.allCases {
            XCTAssertGreaterThanOrEqual(contrast(station.onFill, station.fill), 4.5, "\(station)")
        }
    }
}
