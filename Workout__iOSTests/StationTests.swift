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

    func testHomeAndWorkoutGiveSameStationPerCard() throws {
        let c = try TestModelContainer.make()
        let ctx = c.mainContext
        defer { withExtendedLifetime(c) {} }
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        let warmup = TrainingExercise(name: "Warmup", order: 0, sets: 1, reps: 1, rest: 1,
                                      trainingDay: day, type: .warmup)
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Pull-ups", from: 1, to: 5, step: 1, rest: 90),
            trainingDay: day, startingOrder: 1)
        let dips = TrainingExercise(name: "Dips", order: 6, sets: 3, reps: 10, rest: 90,
                                    trainingDay: day, type: .dynamic)
        let balance = TrainingExercise(name: "Hand balance", order: 7, sets: 1, reps: 1, rest: 1,
                                       trainingDay: day, type: .handBalanceSession)
        let plank = TrainingExercise(name: "Plank", order: 8, sets: 3, reps: 30, rest: 60,
                                     trainingDay: day, type: .staticType)
        let all = [warmup] + rungs + [dips, balance, plank]
        all.forEach(ctx.insert)
        day.exercises = all

        // Home passes the exercises sorted by order; the workout screen passes `day.exercises`
        // as SwiftData returns them (any order). Both go through the same helper.
        let home = Stations.cardsWithColors(for: day.exercises.sorted { $0.order < $1.order })
        let workout = Stations.cardsWithColors(for: Array(day.exercises.reversed()))

        XCTAssertEqual(home.cards.map(\.id), workout.cards.map(\.id))
        XCTAssertEqual(home.cards.map { home.colors[$0.id] }, workout.cards.map { workout.colors[$0.id] })
        XCTAssertEqual(home.cards.map { home.colors[$0.id] }, [.steel, .lime, .orange, .steel, .green])
    }

    func testExerciseIconIsChosenByTypeOnly() {
        let table: [(ExerciseType, ExerciseIcon)] = [
            (.dynamic, .reps),
            (.ladder, .ladder),
            (.staticType, .hold),
            (.warmup, .warmup),
            (.flexibilitySession, .flexibility),
            (.handBalanceSession, .handBalance)
        ]
        for (type, expected) in table {
            XCTAssertEqual(ExerciseIcon(type: type), expected, "\(type)")
        }
        // Every type has its own icon.
        XCTAssertEqual(Set(table.map(\.1)).count, table.count)
    }

    func testLadderCardUsesLadderIconWhateverTheRungType() throws {
        let container = try ModelContainer(for: TrainingDay.self, TrainingExercise.self, SetLog.self,
                                           configurations: .init(isStoredInMemoryOnly: true))
        let day = TrainingDay(date: Date())
        container.mainContext.insert(day)
        let group = UUID()
        let rungs = (1...3).map { rung in
            let ex = TrainingExercise(name: "Pull-ups", order: rung, sets: 1, reps: rung, rest: 60,
                                      setsDone: 0, trainingDay: day, type: .dynamic)
            ex.ladderGroupID = group
            return ex
        }
        let card = try XCTUnwrap(WorkoutCard.makeCards(from: rungs).first)
        XCTAssertTrue(card.isLadder)
        XCTAssertEqual(ExerciseIcon(card: card), .ladder)
    }

    private func hexString(_ color: Color) -> String {
        let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    func testFillHexValues() {
        XCTAssertEqual(hexString(StationColor.lime.fill), "#C8F031")
        XCTAssertEqual(hexString(StationColor.orange.fill), "#FF6A2B")
        XCTAssertEqual(hexString(StationColor.green.fill), "#2A8654")
        XCTAssertEqual(hexString(StationColor.steel.fill), "#4D5359")
        XCTAssertEqual(hexString(ParkTheme.parkGreen), "#2A8654")
        XCTAssertEqual(hexString(ParkTheme.steelDark), "#4D5359")
    }

    func testTenCardCycleWithInterleavedSessions() throws {
        let c = try TestModelContainer.make()
        let ctx = c.mainContext
        defer { withExtendedLifetime(c) {} }
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        let types: [ExerciseType] = [
            .dynamic, .warmup, .dynamic, .dynamic, .flexibilitySession,
            .dynamic, .staticType, .handBalanceSession, .dynamic, .dynamic
        ]
        let exercises = types.enumerated().map { i, t -> TrainingExercise in
            let ex = TrainingExercise(name: "Ex \(i)", order: i, sets: 3, reps: 10, rest: 60,
                                      setsDone: 0, trainingDay: day, type: t)
            ctx.insert(ex)
            return ex
        }
        let cards = WorkoutCard.makeCards(from: exercises)
        let colors = Stations.colors(for: cards)
        XCTAssertEqual(cards.map { colors[$0.id] }, [
            .lime, .steel, .orange, .green, .steel,
            .lime, .orange, .steel, .green, .lime
        ])
    }

    func testColorsForTypes() {
        let types: [ExerciseType] = [.warmup, .dynamic, .ladder, .staticType, .handBalanceSession, .dynamic]
        XCTAssertEqual(Stations.colors(forTypes: types), [.steel, .lime, .orange, .green, .steel, .lime])
    }

    func testPresetStructureLines() throws {
        let c = try TestModelContainer.make()
        defer { withExtendedLifetime(c) {} }
        let preset = Preset(name: "P")
        c.mainContext.insert(preset)
        func line(_ type: ExerciseType, ladder: Bool = false) -> String {
            let ex = PresetExercise(name: "X", sets: 3, reps: 10, rest: 90, preset: preset, type: type)
            if ladder { ex.ladderGroupID = UUID() }
            return PresetExerciseItem.structureLine(for: ex)
        }
        XCTAssertEqual(line(.dynamic), "3 × 10 · rest 90 s")
        XCTAssertEqual(line(.staticType), "3 × 10 s")
        XCTAssertEqual(line(.dynamic, ladder: true), "10 reps")
        XCTAssertEqual(line(.warmup), "Session")
        XCTAssertEqual(line(.handBalanceSession), "Session")
    }

    func testOnFillContrast() {
        for station in StationColor.allCases {
            XCTAssertGreaterThanOrEqual(contrast(station.onFill, station.fill), 4.5, "\(station)")
        }
    }
}
