import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class TrainingRepositorySetLogTests: XCTestCase {
    private func make(sets: Int) throws -> (ModelContainer, TrainingRepository, TrainingExercise) {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let ex = TrainingExercise(name: "Push-ups", sets: sets, reps: 8, rest: 60, trainingDay: day, type: .dynamic)
        ctx.insert(ex)
        return (container, TrainingRepository(context: ctx), ex)
    }

    func testLogSetAppendsLogAndIncrementsSetsDone() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        XCTAssertTrue(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(ex.setLogs.count, 1)
        XCTAssertEqual(ex.setLogs[0].index, 0)
        XCTAssertEqual(ex.setLogs[0].value, 8)
    }

    func testLogSetStopsAtPlannedSets() throws {
        let (c, repo, ex) = try make(sets: 1)
        defer { withExtendedLifetime(c) {} }
        XCTAssertTrue(try repo.logSet(for: ex, value: 8))
        XCTAssertFalse(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testLogSetWhenSetsReducedBelowDone() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        for _ in 0..<3 { try repo.logSet(for: ex, value: 8) }
        ex.sets = 2
        XCTAssertFalse(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 3)
    }

    func testUndoRemovesHighestIndexLog() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        try repo.logSet(for: ex, value: 8)
        try repo.logSet(for: ex, value: 6)
        XCTAssertTrue(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setLogs.count, 1)
        XCTAssertEqual(ex.setLogs[0].value, 8)
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testUndoLegacySetWithoutLog() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        ex.setsDone = 2
        XCTAssertTrue(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testUndoAtZeroReturnsFalse() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        XCTAssertFalse(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setsDone, 0)
    }

    func testDeleteExercisesRemovesAllGivenAndKeepsOthers() throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let rungs = TrainingViewModel.makeLadderExercises(
            from: LadderExerciseSubmitResult(name: "Pull-ups", from: 1, to: 3, step: 1, rest: 90),
            trainingDay: day, startingOrder: 0)
        let dips = TrainingExercise(name: "Dips", order: 3, sets: 3, reps: 10, rest: 90,
                                    trainingDay: day, type: .dynamic)
        (rungs + [dips]).forEach(ctx.insert)
        day.exercises = rungs + [dips]
        try ctx.save()
        let repo = TrainingRepository(context: ctx)

        try repo.deleteExercises(rungs)

        XCTAssertEqual(day.exercises.map(\.name), ["Dips"])
        let stored = try ctx.fetch(FetchDescriptor<TrainingExercise>())
        XCTAssertEqual(stored.map(\.name), ["Dips"])
        XCTAssertFalse(ctx.hasChanges, "one save after all deletes")
    }
}

@MainActor
final class TrainingRepositoryDeleteDayTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }
    private let date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20))!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try TestModelContainer.make()
    }

    @discardableResult
    private func addDay(_ date: Date, exercises: Int) -> TrainingDay {
        let day = TrainingDay(date: date)
        ctx.insert(day)
        for order in 0..<exercises {
            let exercise = TrainingExercise(name: "Dips", order: order, sets: 3, reps: 10, rest: 90,
                                            setsDone: 1, trainingDay: day, type: .dynamic)
            ctx.insert(exercise)
            ctx.insert(SetLog(index: 0, value: 10, loggedAt: date, exercise: exercise))
        }
        return day
    }

    private func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try ctx.fetchCount(FetchDescriptor<T>())
    }

    func test_deleteTrainingDay_removesItsExercisesAndSetLogs() async throws {
        let day = addDay(date, exercises: 2)
        try ctx.save()

        try await TrainingRepository(context: ctx).deleteTrainingDay(trainingDay: day)

        XCTAssertEqual(try count(TrainingDay.self), 0)
        XCTAssertEqual(try count(TrainingExercise.self), 0)
        XCTAssertEqual(try count(SetLog.self), 0)
    }

    func test_deleteTrainingDay_removesSyncDuplicatesOfTheDate_only() async throws {
        let shown = addDay(date, exercises: 1)
        addDay(date, exercises: 0)                                     // empty twin after a merge
        addDay(date.addingTimeInterval(3600), exercises: 1)            // same date, other time
        let other = addDay(date.addingTimeInterval(86_400), exercises: 1)
        try ctx.save()

        try await TrainingRepository(context: ctx).deleteTrainingDay(trainingDay: shown)

        let days = try ctx.fetch(FetchDescriptor<TrainingDay>())
        XCTAssertEqual(days.count, 1)
        XCTAssertTrue(days.first === other)
        XCTAssertEqual(try count(TrainingExercise.self), 1)
        XCTAssertEqual(try count(SetLog.self), 1)
    }

    func test_deleteTrainingDay_thenPresetCanCreateTheDateAgain() async throws {
        let shown = addDay(date, exercises: 1)
        addDay(date, exercises: 0)
        let preset = Preset(name: "Push")
        ctx.insert(preset)
        try ctx.save()

        try await TrainingRepository(context: ctx).deleteTrainingDay(trainingDay: shown)
        try await PresetsRepository(context: ctx).createTrainingDayFromPreset(date: date, preset: preset)

        XCTAssertEqual(try count(TrainingDay.self), 1)
    }
}
