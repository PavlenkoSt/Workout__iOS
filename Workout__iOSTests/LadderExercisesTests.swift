import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class LadderExercisesTests: XCTestCase {
    func testAscendingLadderSharesOneGroupID() throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let id = UUID()
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Pull-ups", from: 1, to: 5, step: 1, rest: 120),
            trainingDay: day, startingOrder: 1, groupID: id)
        XCTAssertEqual(rungs.map(\.reps), [1, 2, 3, 4, 5])
        XCTAssertEqual(rungs.map(\.order), [1, 2, 3, 4, 5])
        XCTAssertTrue(rungs.allSatisfy { $0.ladderGroupID == id && $0.sets == 1 })
    }

    func testDescendingLadder() throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Dips", from: 5, to: 1, step: 2, rest: 60),
            trainingDay: day, startingOrder: 0)
        XCTAssertEqual(rungs.map(\.reps), [5, 3, 1])
        XCTAssertEqual(Set(rungs.compactMap(\.ladderGroupID)).count, 1)
    }

    func testNewExerciseDefaultsHaveNoLogsAndNoGroup() throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let ex = TrainingExercise(name: "Push-ups", sets: 3, reps: 10, rest: 60, trainingDay: day, type: .dynamic)
        ctx.insert(ex)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertNil(ex.ladderGroupID)
    }
}
