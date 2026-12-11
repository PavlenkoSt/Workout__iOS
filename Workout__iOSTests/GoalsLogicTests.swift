import XCTest
@testable import Workout__iOS

@MainActor
final class GoalsLogicTests: XCTestCase {
    func testProgressIsZeroWhenTargetIsZero() {
        XCTAssertEqual(GoalsLogic.progress(count: 5, target: 0), 0)
    }

    func testProgressClampsToOne() {
        XCTAssertEqual(GoalsLogic.progress(count: 15, target: 10), 1)
    }

    func testProgressIsRatio() {
        XCTAssertEqual(GoalsLogic.progress(count: 3, target: 10), 0.3, accuracy: 0.0001)
    }

    func testProgressNeverNegative() {
        XCTAssertEqual(GoalsLogic.progress(count: -2, target: 10), 0)
    }

    func testPendingAndCompletedSplitByStatus() {
        let a = Goal(name: "A", count: 1, targetCount: 10, unit: .reps)
        let b = Goal(name: "B", count: 10, targetCount: 10, unit: .reps)
        let c = Goal(name: "C", count: 12, targetCount: 10, unit: .sec)
        XCTAssertEqual(GoalsLogic.pending([a, b, c]).map(\.name), ["A"])
        XCTAssertEqual(GoalsLogic.completed([a, b, c]).map(\.name), ["B", "C"])
    }

    func testWouldCreateNewRecordWhenNoMatch() {
        let goal = Goal(name: "Pull ups", count: 10, targetCount: 10, unit: .reps)
        XCTAssertTrue(GoalsLogic.wouldCreateNewRecord(for: goal, records: []))
        let other = RecordModel(exercise: "Pull ups", count: 5, unit: .sec, date: .now)
        XCTAssertTrue(GoalsLogic.wouldCreateNewRecord(for: goal, records: [other]))
    }

    func testWouldNotCreateNewRecordWhenNameAndUnitMatch() {
        let goal = Goal(name: "  Pull Ups ", count: 10, targetCount: 10, unit: .reps)
        let low = RecordModel(exercise: "pull ups", count: 1, unit: .reps, date: .now)
        let high = RecordModel(exercise: "PULL UPS", count: 99, unit: .reps, date: .now)
        XCTAssertFalse(GoalsLogic.wouldCreateNewRecord(for: goal, records: [low]))
        XCTAssertFalse(GoalsLogic.wouldCreateNewRecord(for: goal, records: [high]))
    }
}
