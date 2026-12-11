import XCTest
import SwiftUI
import UIKit
import SwiftData
@testable import Workout__iOS

@MainActor
final class ParkComponentsTests: XCTestCase {
    func testEveryPictogramHasAnAsset() {
        for pictogram in Pictogram.allCases {
            let image = UIImage(named: pictogram.assetName)
            XCTAssertNotNil(image, "missing asset \(pictogram.assetName)")
            XCTAssertEqual(image?.renderingMode, .alwaysTemplate, "\(pictogram.assetName) must be a template image")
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
}
