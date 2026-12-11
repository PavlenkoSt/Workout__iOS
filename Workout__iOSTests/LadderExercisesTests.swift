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
        XCTAssertEqual(WorkoutCard.makeCards(from: day.exercises).map(\.title), ["Warm-up", "Dips", "Pull-ups"])

        // Move Dips (card 1) to the top: the ladder stays one group after it.
        TrainingViewModel.reorderCards(day.exercises, from: IndexSet(integer: 1), to: 0)
        let again = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(again.map(\.name), ["Dips", "Warmup", "Pull-ups", "Pull-ups", "Pull-ups"])
        XCTAssertEqual(again.map(\.order), [0, 1, 2, 3, 4])
    }

    // MARK: Edit sheet keeps the exercise type

    func testEditSheetStartsOnEditedType() {
        XCTAssertEqual(ExerciseSheet.initialExerciseType(editing: nil), .dynamic)
        XCTAssertEqual(ExerciseSheet.initialExerciseType(editing: .ladder), .ladder)
        XCTAssertEqual(ExerciseSheet.initialExerciseType(editing: .staticType), .staticType)
        XCTAssertEqual(ExerciseSheet.initialExerciseType(editing: .warmup), .warmup)
    }

    func testLadderValidationRejectsOnlyEqualFromAndTo() {
        let equal = LadderExerciseForm.validate(from: "5", to: "5", step: "1", rest: "120")
        XCTAssertEqual(equal[.to], "Must differ from From")
        XCTAssertTrue(LadderExerciseForm.validate(from: "1", to: "5", step: "1", rest: "120").isEmpty)
        XCTAssertTrue(LadderExerciseForm.validate(from: "5", to: "1", step: "1", rest: "120").isEmpty)
        let zero = LadderExerciseForm.validate(from: "0", to: "5", step: "1", rest: "120")
        XCTAssertEqual(zero[.from], "Must be > 0")
        XCTAssertNil(zero[.to])
        let bad = LadderExerciseForm.validate(from: "1", to: "5", step: "0", rest: "")
        XCTAssertEqual(bad[.step], "Must be > 0")
        XCTAssertEqual(bad[.rest], "Must be > 0")
    }

    func testEditingLadderRungUsesSetsAndRepsForm() {
        XCTAssertEqual(ExerciseSheet.formKind(for: .ladder, isEditing: true), .setsAndReps)
        XCTAssertEqual(ExerciseSheet.formKind(for: .ladder, isEditing: false), .newLadder)
        XCTAssertEqual(ExerciseSheet.formKind(for: .staticType, isEditing: true), .setsAndReps)
        XCTAssertEqual(ExerciseSheet.formKind(for: .handBalanceSession, isEditing: true), .simple)
    }

    func testUpdateDefaultExerciseKeepsLadderAndStaticTypes() async throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let groupID = UUID()
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Pull-ups", from: 1, to: 3, step: 1, rest: 90),
            trainingDay: day, startingOrder: 0, groupID: groupID)
        rungs.forEach(ctx.insert)
        let plank = TrainingExercise(name: "Plank", order: 3, sets: 3, reps: 30, rest: 60,
                                     trainingDay: day, type: .staticType)
        ctx.insert(plank)
        // A rung saved with the `.ladder` type (the sheet must not turn it into `.dynamic`).
        let legacyRung = TrainingExercise(name: "Dips", order: 4, sets: 1, reps: 2, rest: 60,
                                          trainingDay: day, type: .ladder)
        legacyRung.ladderGroupID = UUID()
        ctx.insert(legacyRung)
        let vm = TrainingViewModel(repository: TrainingRepository(context: ctx),
                                   presetsRepository: PresetsRepository(context: ctx))

        // The sheet passes the type it started on (the edited exercise's type) through.
        let rung = rungs[1]
        vm.updateDefaultExercise(
            exerciseToEdit: rung,
            exerciseFormResult: DefaultExerciseSubmitResult(
                exerciseType: ExerciseSheet.initialExerciseType(editing: rung.type),
                name: "Pull-ups", reps: 4, sets: 1, rest: 90))
        vm.updateDefaultExercise(
            exerciseToEdit: plank,
            exerciseFormResult: DefaultExerciseSubmitResult(
                exerciseType: ExerciseSheet.initialExerciseType(editing: plank.type),
                name: "Plank", reps: 45, sets: 3, rest: 60))
        vm.updateDefaultExercise(
            exerciseToEdit: legacyRung,
            exerciseFormResult: DefaultExerciseSubmitResult(
                exerciseType: ExerciseSheet.initialExerciseType(editing: legacyRung.type),
                name: "Dips", reps: 3, sets: 1, rest: 60))

        XCTAssertEqual(rung.type, .dynamic)
        XCTAssertEqual(rung.ladderGroupID, groupID)
        XCTAssertEqual(rung.reps, 4)
        XCTAssertEqual(plank.type, .staticType)
        XCTAssertEqual(plank.reps, 45)
        XCTAssertEqual(legacyRung.type, .ladder)
        XCTAssertEqual(legacyRung.reps, 3)
        // `saveChanges` saves in a Task: keep the container alive until it ran.
        try await Task.sleep(for: .milliseconds(100))
        withExtendedLifetime(container) {}
    }
}
