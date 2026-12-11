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

    func testMoveLadderGroupKeepsRungsTogether() throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let warmup = TrainingExercise(name: "Warmup", order: 0, sets: 1, reps: 1, rest: 0,
                                      trainingDay: day, type: .warmup)
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Pull-ups", from: 1, to: 3, step: 1, rest: 90),
            trainingDay: day, startingOrder: 1)
        let dips = TrainingExercise(name: "Dips", order: 4, sets: 3, reps: 10, rest: 90,
                                    trainingDay: day, type: .dynamic)
        let all = [warmup] + rungs + [dips]
        all.forEach(ctx.insert)
        day.exercises = all

        // Cards: [Warmup, Pull-ups ladder, Dips]. Move the ladder (card 1) to the end.
        TrainingViewModel.reorderCards(day.exercises, from: IndexSet(integer: 1), to: 3)

        let sorted = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(sorted.map(\.name), ["Warmup", "Dips", "Pull-ups", "Pull-ups", "Pull-ups"])
        XCTAssertEqual(sorted.map(\.order), [0, 1, 2, 3, 4])
        XCTAssertEqual(sorted.suffix(3).map(\.reps), [1, 2, 3], "rung order inside the group is kept")
        XCTAssertEqual(WorkoutCard.makeCards(from: day.exercises).map(\.title), ["Warmup", "Dips", "Pull-ups"])

        // Move Dips (card 1) to the top: the ladder stays one group after it.
        TrainingViewModel.reorderCards(day.exercises, from: IndexSet(integer: 1), to: 0)
        let again = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(again.map(\.name), ["Dips", "Warmup", "Pull-ups", "Pull-ups", "Pull-ups"])
        XCTAssertEqual(again.map(\.order), [0, 1, 2, 3, 4])
    }
}
