import XCTest
import SwiftUI
import UIKit
import SwiftData
@testable import Workout__iOS

@MainActor
final class ParkComponentsTests: XCTestCase {
    func testEveryExerciseIconResolves() {
        for icon in ExerciseIcon.allCases {
            switch icon.source {
            case .system(let name):
                XCTAssertNotNil(UIImage(systemName: name), "missing SF Symbol \(name)")
            case .asset(let name):
                let image = UIImage(named: name)
                XCTAssertNotNil(image, "missing asset \(name)")
                XCTAssertEqual(image?.renderingMode, .alwaysTemplate, "\(name) must be a template image")
            }
        }
    }

    func testChalkStrokeJitterIsDeterministic() {
        let geometry = (CGPoint(x: 2, y: 1), CGPoint(x: 2, y: 21))
        let rect = CGRect(x: 0, y: 0, width: 40, height: 22)
        let first = ChalkStroke(geometry: geometry, seed: 3).path(in: rect)
        let second = ChalkStroke(geometry: geometry, seed: 3).path(in: rect)
        let other = ChalkStroke(geometry: geometry, seed: 4).path(in: rect)
        XCTAssertEqual(first.description, second.description)
        XCTAssertNotEqual(first.description, other.description)
    }

    func testEmptyLadderHasNoSize() {
        let host = UIHostingController(rootView: SteelLadderBar(steps: [], currentIndex: nil, station: .lime))
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 400))
        XCTAssertEqual(size, .zero)
    }

    func testEmptyTallyHasNoSize() {
        let host = UIHostingController(rootView: ChalkTally(done: 0, total: 0, color: .black))
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 400))
        XCTAssertEqual(size, .zero)
    }

    // MARK: ChalkTally

    func testTallyAccessibilityText() {
        XCTAssertEqual(ChalkTally(done: 3, total: 7, color: .black).accessibilityText, "3 of 7 sets")
    }

    func testTallyClampsDoneToTotal() {
        let tally = ChalkTally(done: 9, total: 7, color: .black)
        XCTAssertEqual(tally.done, 7)
        XCTAssertEqual(tally.accessibilityText, "7 of 7 sets")
        XCTAssertEqual(ChalkTally(done: -2, total: 3, color: .black).done, 0)
    }

    func testTallyWidthIsBoundedForLongPlans() {
        let thirty = ChalkTally(done: 14, total: 30, color: .black)
        let ten = ChalkTally(done: 10, total: 10, color: .black)
        XCTAssertEqual(thirty.strokeCount, 10)
        XCTAssertEqual(thirty.overflow, 20)
        XCTAssertEqual(thirty.strokesWidth, ten.strokesWidth)
        XCTAssertEqual(ten.overflow, 0)

        let size30 = UIHostingController(rootView: thirty).sizeThatFits(in: CGSize(width: 1000, height: 400))
        let size10 = UIHostingController(rootView: ten).sizeThatFits(in: CGSize(width: 1000, height: 400))
        // Only the "+20" label is added: far less than the 20 extra strokes would take.
        XCTAssertGreaterThan(size30.width, size10.width)
        XCTAssertLessThan(size30.width - size10.width, 60)
    }

    func testTallyStrikesOnlyCompleteGroupsOfFive() {
        XCTAssertFalse(ChalkTally(done: 4, total: 5, color: .black).isStruck(group: 0))
        XCTAssertTrue(ChalkTally(done: 5, total: 5, color: .black).isStruck(group: 0))
        // Four strokes is not a group of five, even when all are done.
        XCTAssertFalse(ChalkTally(done: 4, total: 4, color: .black).isStruck(group: 0))
        let ten = ChalkTally(done: 7, total: 10, color: .black)
        XCTAssertTrue(ten.isStruck(group: 0))
        XCTAssertFalse(ten.isStruck(group: 1))
        XCTAssertTrue(ChalkTally(done: 10, total: 10, color: .black).isStruck(group: 1))
    }

    func testTallyWidthGrowsWithEachStroke() {
        let four = ChalkTally(done: 0, total: 4, color: .black).strokesWidth
        let five = ChalkTally(done: 0, total: 5, color: .black).strokesWidth
        let six = ChalkTally(done: 0, total: 6, color: .black).strokesWidth
        XCTAssertGreaterThan(five, four)
        // The sixth stroke starts a new group, so it adds more than one stroke pitch.
        XCTAssertGreaterThan(six - five, five - four)
    }

    func testTallyAccessibilityTextStaysExactAboveCap() {
        XCTAssertEqual(ChalkTally(done: 14, total: 30, color: .black).accessibilityText, "14 of 30 sets")
        XCTAssertEqual(ChalkTally(done: 3, total: 11, color: .black).accessibilityText, "3 of 11 sets")
    }

    // MARK: SteelLadderBar

    private func steps(_ rungs: [Int], done: Int, day: TrainingDay) -> [WorkoutStep] {
        rungs.enumerated().map { index, reps in
            let exercise = TrainingExercise(name: "Pull-ups", sets: 1, reps: reps, rest: 60,
                                            trainingDay: day, type: .ladder)
            return WorkoutStep(exercise: exercise, target: reps, isDone: index < done)
        }
    }

    func testLadderAccessibilityTextUsesUnit() throws {
        let c = try TestModelContainer.make()
        let day = TrainingDay(date: .now)
        c.mainContext.insert(day)
        let rungs = steps([1, 2, 3, 4, 5], done: 3, day: day)

        let reps = SteelLadderBar(steps: rungs, currentIndex: 3, station: .lime)
        XCTAssertEqual(reps.accessibilityText, "Ladder, 3 of 5 rungs done, current rung 4 reps")

        let seconds = SteelLadderBar(steps: rungs, currentIndex: 3, station: .lime, unit: "sec")
        XCTAssertEqual(seconds.accessibilityText, "Ladder, 3 of 5 rungs done, current rung 4 sec")

        let finished = SteelLadderBar(steps: steps([1, 2], done: 2, day: day), currentIndex: nil, station: .lime)
        XCTAssertEqual(finished.accessibilityText, "Ladder, 2 of 2 rungs done")
    }

    func testSixteenRungLadderFitsWidth() throws {
        let c = try TestModelContainer.make()
        let day = TrainingDay(date: .now)
        c.mainContext.insert(day)
        let rungs = steps(Array(repeating: 20, count: 16), done: 5, day: day)
        let width: CGFloat = 342
        let host = UIHostingController(rootView: SteelLadderBar(steps: rungs, currentIndex: 5, station: .lime))
        let size = host.sizeThatFits(in: CGSize(width: width, height: 400))
        XCTAssertLessThanOrEqual(size.width, width)
        XCTAssertGreaterThan(size.height, 0)

        // The current outline stays inside its own column.
        let column = width / 16
        let metrics = CollarMetrics(columnWidth: column)
        XCTAssertGreaterThan(metrics.collarWidth, 0)
        XCTAssertLessThanOrEqual(metrics.collarWidth + 2 * metrics.ringInset, column - 2 * CollarMetrics.edgeClearance)
    }

    func testCollarMetricsKeepFullSizeOnWideColumns() {
        let metrics = CollarMetrics(columnWidth: 68)
        XCTAssertEqual(metrics.collarWidth, 18)
        XCTAssertEqual(metrics.ringInset, 5)
    }

    func testDenseLadderShowsEveryOtherNumberAndAnchors() {
        // Up to 25 steps every number shows.
        XCTAssertTrue((0..<25).allSatisfy { SteelLadderBar.showsNumber(at: $0, count: 25, currentIndex: 7) })

        let count = 30, current = 13
        let shown = (0..<count).filter { SteelLadderBar.showsNumber(at: $0, count: count, currentIndex: current) }
        XCTAssertTrue(shown.contains(0))
        XCTAssertTrue(shown.contains(current))
        XCTAssertTrue(shown.contains(count - 1))
        XCTAssertLessThanOrEqual(shown.count, count / 2 + 2)
        // No two shown numbers sit side by side, so each has its neighbours' space.
        XCTAssertFalse(zip(shown, shown.dropFirst()).contains { $1 - $0 == 1 })
    }

    func testDenseLadderFitsWidth() throws {
        let c = try TestModelContainer.make()
        let day = TrainingDay(date: .now)
        c.mainContext.insert(day)
        let rungs = steps(Array(10...39), done: 13, day: day)
        let width: CGFloat = 342
        let host = UIHostingController(rootView: SteelLadderBar(steps: rungs, currentIndex: 13, station: .orange))
        let size = host.sizeThatFits(in: CGSize(width: width, height: 400))
        // 30 columns of 11.4 pt round to whole pixels: allow one pixel at 3x.
        XCTAssertLessThanOrEqual(size.width, width + 0.34)
    }
}
