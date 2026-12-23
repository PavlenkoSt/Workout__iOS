import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class WorkoutViewModelTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_000_000)

    private struct Env {
        let container: ModelContainer
        let ctx: ModelContext
        let day: TrainingDay
        let vm: WorkoutViewModel
        let timer: RestTimer
        let notifier: FakeNotifier
    }

    private func makeEnv() throws -> Env {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        let clockValue = clock
        let notifier = FakeNotifier()
        let timer = RestTimer(defaults: UserDefaults(suiteName: UUID().uuidString)!,
                              notifier: notifier, now: { clockValue })
        let vm = WorkoutViewModel(repository: TrainingRepository(context: ctx), restTimer: timer)
        return Env(container: container, ctx: ctx, day: day, vm: vm, timer: timer, notifier: notifier)
    }

    @discardableResult
    private func add(_ e: Env, _ name: String = "Dips", order: Int = 0, sets: Int = 3, reps: Int = 10,
                     rest: Int = 90, type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  trainingDay: e.day, type: type)
        ex.ladderGroupID = group
        e.ctx.insert(ex)
        return ex
    }

    func testLogUsesTargetAndStartsRest() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .logged(cardCompleted: false))
        XCTAssertEqual(ex.setLogs.map(\.value), [10])
        XCTAssertEqual(e.timer.remaining(at: clock), 90)
    }

    func testLadderLogsCurrentRung() throws {
        let e = try makeEnv()
        let g = UUID()
        let rungs = (1...5).map { add(e, "Pull-ups", order: $0, sets: 1, reps: $0, group: g) }
        let card = WorkoutCard.makeCards(from: rungs)[0]
        for _ in 0..<3 { e.vm.logNextSet(in: card, isLastCard: false) }
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(rungs[3].setLogs.map(\.value), [4])
        XCTAssertEqual(rungs[4].setsDone, 0)
    }

    func testCompletingCardReportsIt() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .logged(cardCompleted: true))
    }

    func testNoRestAfterFinalSetOfLastCard() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testFinalSetOfLastCardStopsRunningRest() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 2)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: false))
        XCTAssertTrue(e.timer.isRunning(at: clock))
        let cancelsBefore = e.notifier.cancelCount
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
        XCTAssertGreaterThan(e.notifier.cancelCount, cancelsBefore)
    }

    func testSessionLogsOneWithoutRest() throws {
        let e = try makeEnv()
        let ex = add(e, "Warmup", sets: 1, reps: 15, type: .warmup)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(ex.setLogs.map(\.value), [1])
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testCompleteCardIsNothingToLog() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testLogHoldStoresActualSeconds() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 3, reps: 45, rest: 60, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 38, isLastCard: false), .logged(cardCompleted: false))
        XCTAssertEqual(ex.setLogs.map(\.value), [38])
        XCTAssertEqual(e.timer.remaining(at: clock), 60)
    }

    func testLogHoldOfZeroSecondsLogsNothing() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 3, reps: 45, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 0, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testLogHoldOnRepsCardLogsNothing() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 30, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testFinalHoldOfLastCardStopsRunningRest() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 2, reps: 45, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logHold(in: card, seconds: 50, isLastCard: true)
        XCTAssertTrue(e.timer.isRunning(at: clock))
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 20, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testUndoStopsRest() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertTrue(e.timer.isRunning(at: clock))
        e.vm.undoLastSet(in: card)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testWorkoutStartUsesLogWithinThreeHoursBeforeOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0), b = add(e, "Rows", order: 1)
        let oneHourBefore = clock.addingTimeInterval(-3600)
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(-600), exercise: a))
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: oneHourBefore, exercise: b))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), oneHourBefore)
    }

    func testWorkoutStartIgnoresLogEightHoursBeforeOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0)
        // A morning GtG set from Home, 8 hours before the workout screen opened.
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(-8 * 3600), exercise: a))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    func testWorkoutStartIgnoresLogAfterOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0)
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(120), exercise: a))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    func testWorkoutStartFallsBackToOpenedAt() throws {
        let e = try makeEnv()
        add(e)
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    private func pastDay(_ e: Env, daysAgo: Int, reps: Int) {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: e.day.date)!
        let day = TrainingDay(date: date)
        e.ctx.insert(day)
        let ex = TrainingExercise(name: "Dips", order: 0, sets: 2, reps: reps, rest: 90,
                                  setsDone: 2, trainingDay: day, type: .dynamic)
        e.ctx.insert(ex)
    }

    func testHistoriesUsePastDaysOnly() throws {
        let e = try makeEnv()
        let today = add(e)
        today.setsDone = 3
        pastDay(e, daysAgo: 1, reps: 8)
        pastDay(e, daysAgo: 3, reps: 12)
        let cards = WorkoutCard.makeCards(from: [today])
        let history = e.vm.histories(for: cards, before: e.day.date)[cards[0].id]
        XCTAssertEqual(history, ExerciseHistory(lastTime: "8 · 8", best: "12 reps"))
    }

    func testHistoriesRespectDayLimit() throws {
        let e = try makeEnv()
        let today = add(e)
        pastDay(e, daysAgo: 1, reps: 8)
        pastDay(e, daysAgo: 3, reps: 12)
        let cards = WorkoutCard.makeCards(from: [today])
        let history = e.vm.histories(for: cards, before: e.day.date, dayLimit: 1)[cards[0].id]
        XCTAssertEqual(history, ExerciseHistory(lastTime: "8 · 8", best: "8 reps"))
    }

    func testHistoriesAreEmptyWithoutPastDays() throws {
        let e = try makeEnv()
        let cards = WorkoutCard.makeCards(from: [add(e)])
        XCTAssertEqual(e.vm.histories(for: cards, before: e.day.date)[cards[0].id], .empty)
    }

    // MARK: - Automatic records

    private func pastSets(_ e: Env, _ name: String = "Pull-ups", daysAgo: Int = 1, values: [Int],
                          type: ExerciseType = .dynamic) {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: e.day.date)!
        let day = TrainingDay(date: date)
        e.ctx.insert(day)
        let ex = TrainingExercise(name: name, order: 0, sets: values.count, reps: 10, rest: 90,
                                  setsDone: values.count, trainingDay: day, type: type)
        e.ctx.insert(ex)
        for (i, value) in values.enumerated() {
            e.ctx.insert(SetLog(index: i, value: value, loggedAt: date, exercise: ex))
        }
    }

    private func records(_ e: Env) throws -> [RecordModel] {
        try e.ctx.fetch(FetchDescriptor<RecordModel>())
    }

    private func fillRecords(_ e: Env, count: Int) {
        for i in 0..<count {
            e.ctx.insert(RecordModel(exercise: "Other \(i)", count: 1, unit: .reps, date: clock))
        }
    }

    @discardableResult
    private func logOne(_ e: Env, _ name: String = "Pull-ups", reps: Int = 12,
                        type: ExerciseType = .dynamic) -> TrainingExercise {
        let ex = add(e, name, reps: reps, type: type)
        e.vm.logNextSet(in: WorkoutCard.makeCards(from: [ex])[0], isLastCard: false)
        return ex
    }

    func testBetterSetCreatesAutomaticRecord() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        logOne(e)
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(try records(e).count, 1)
        XCTAssertEqual(record.exercise, "Pull-ups")
        XCTAssertEqual(record.count, 12)
        XCTAssertEqual(record.unit, .reps)
        XCTAssertTrue(record.isAutomatic)
        XCTAssertEqual(e.vm.lastRecord,
                       RecordEvent(exercise: "Pull-ups", value: 12, unit: .reps, saved: true))
        e.vm.clearRecordEvent()
        XCTAssertNil(e.vm.lastRecord)
    }

    func testFirstEverSetIsNotARecord() throws {
        let e = try makeEnv()
        logOne(e)
        XCTAssertTrue(try records(e).isEmpty)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testEarlierSetsOfTodayCountAsHistory() throws {
        let e = try makeEnv()
        pastSets(e, values: [5])
        let ex = add(e, "Pull-ups", reps: 15)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        e.vm.clearRecordEvent()
        ex.reps = 12
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertNil(e.vm.lastRecord)
        XCTAssertEqual(try records(e).map(\.count), [15])
    }

    func testFirstLadderMakesNoRecordEvents() throws {
        let e = try makeEnv()
        let g = UUID()
        let rungs = (1...5).map { add(e, "Pull-ups", order: $0, sets: 1, reps: $0, group: g) }
        let card = WorkoutCard.makeCards(from: rungs)[0]
        for _ in 1...5 {
            e.vm.logNextSet(in: card, isLastCard: false)
            XCTAssertNil(e.vm.lastRecord)
        }
        XCTAssertTrue(try records(e).isEmpty)
    }

    func testLegacySetsWithoutLogsCountAtPlannedReps() throws {
        let e = try makeEnv()
        let date = Calendar.current.date(byAdding: .day, value: -30, to: e.day.date)!
        let day = TrainingDay(date: date)
        e.ctx.insert(day)
        e.ctx.insert(TrainingExercise(name: "Pull-ups", order: 0, sets: 3, reps: 15, rest: 90,
                                      setsDone: 3, trainingDay: day, type: .dynamic))
        let ex = add(e, "Pull-ups", reps: 12)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertTrue(try records(e).isEmpty)
        XCTAssertNil(e.vm.lastRecord)
        // Above today's 12, still under the legacy 15.
        ex.reps = 13
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertNil(e.vm.lastRecord)
        ex.reps = 16
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(try records(e).map(\.count), [16])
    }

    // MARK: - Undo of an automatic record

    func testUndoDeletesACreatedRecord() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        let ex = logOne(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.undoLastSet(in: card)
        XCTAssertTrue(try records(e).isEmpty)
        XCTAssertNil(e.vm.lastRecord)
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(try records(e).map(\.count), [12])
    }

    func testUndoRestoresAnUpdatedRecord() throws {
        let e = try makeEnv()
        e.ctx.insert(RecordModel(exercise: "Pull-ups", count: 9, unit: .reps, date: clock))
        let ex = logOne(e)
        e.vm.undoLastSet(in: WorkoutCard.makeCards(from: [ex])[0])
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(record.count, 9)
        XCTAssertEqual(record.date, clock)
        XCTAssertFalse(record.isAutomatic)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testUndoOfALaterSetKeepsTheRecordUntilItsOwnSetIsUndone() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        let ex = logOne(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        ex.reps = 8
        e.vm.logNextSet(in: card, isLastCard: false)
        e.vm.undoLastSet(in: card)
        XCTAssertEqual(try records(e).map(\.count), [12])
        XCTAssertNotNil(e.vm.lastRecord)
        e.vm.undoLastSet(in: card)
        XCTAssertTrue(try records(e).isEmpty)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testUndoKeepsARecordEditedByHandSince() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        let ex = logOne(e)
        let record = try XCTUnwrap(records(e).first)
        record.count = 20
        record.isAutomatic = false
        e.vm.undoLastSet(in: WorkoutCard.makeCards(from: [ex])[0])
        XCTAssertEqual(try records(e).map(\.count), [20])
    }

    func testUndoClearsAnUnsavedRecordEvent() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        fillRecords(e, count: 10)
        let ex = logOne(e)
        e.vm.undoLastSet(in: WorkoutCard.makeCards(from: [ex])[0])
        XCTAssertNil(e.vm.lastRecord)
        XCTAssertEqual(try records(e).count, 10)
    }

    /// Logs 12, then 13 on the same card, then undoes both.
    private func logTwoRecordsAndUndoBoth(_ e: Env) {
        let ex = logOne(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        ex.reps = 13
        e.vm.logNextSet(in: card, isLastCard: false)
        e.vm.undoLastSet(in: card)
        e.vm.undoLastSet(in: card)
    }

    func testUndoingBothRecordSetsDeletesTheCreatedRecord() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        logTwoRecordsAndUndoBoth(e)
        XCTAssertTrue(try records(e).isEmpty)
    }

    func testUndoingBothRecordSetsRestoresTheManualRecord() throws {
        let e = try makeEnv()
        e.ctx.insert(RecordModel(exercise: "Pull-ups", count: 10, unit: .reps, date: clock))
        logTwoRecordsAndUndoBoth(e)
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(try records(e).count, 1)
        XCTAssertEqual(record.count, 10)
        XCTAssertEqual(record.date, clock)
        XCTAssertFalse(record.isAutomatic)
    }

    // MARK: - History cache

    func testEqualSetAfterAnUnsavedBestRaisesNoSecondEvent() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        fillRecords(e, count: 10)
        let ex = logOne(e)
        XCTAssertEqual(e.vm.lastRecord?.saved, false)
        e.vm.clearRecordEvent()
        e.vm.logNextSet(in: WorkoutCard.makeCards(from: [ex])[0], isLastCard: false)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testHistoryIsReadOncePerKeyUntilUndo() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        let ex = logOne(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        // Added behind the view model's back: a cached key does not see it.
        pastSets(e, daysAgo: 2, values: [100])
        ex.reps = 13
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(try records(e).map(\.count), [13])
        e.vm.undoLastSet(in: card)
        e.vm.clearRecordEvent()
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testOpeningTheWorkoutRereadsHistory() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        let ex = logOne(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        pastSets(e, daysAgo: 2, values: [100])
        _ = e.vm.histories(for: [card], before: e.day.date)
        e.vm.clearRecordEvent()
        ex.reps = 13
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testEqualToBestChangesNothing() throws {
        let e = try makeEnv()
        pastSets(e, values: [12])
        logOne(e)
        XCTAssertTrue(try records(e).isEmpty)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testBetterManualRecordStays() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        e.ctx.insert(RecordModel(exercise: "Pull-ups", count: 15, unit: .reps, date: clock))
        logOne(e)
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(try records(e).count, 1)
        XCTAssertEqual(record.count, 15)
        XCTAssertEqual(record.date, clock)
        XCTAssertFalse(record.isAutomatic)
        XCTAssertNil(e.vm.lastRecord)
    }

    func testBeatenManualRecordIsUpdatedByNormalizedName() throws {
        let e = try makeEnv()
        e.ctx.insert(RecordModel(exercise: " pull-UPS ", count: 9, unit: .reps, date: clock))
        logOne(e)
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(try records(e).count, 1)
        XCTAssertEqual(record.count, 12)
        XCTAssertGreaterThan(record.date, clock)
        XCTAssertTrue(record.isAutomatic)
        XCTAssertEqual(e.vm.lastRecord?.saved, true)
    }

    func testHistoryIgnoresOtherNamesAndUnits() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        pastSets(e, "Dips", daysAgo: 2, values: [50])
        pastSets(e, "Pull-ups", daysAgo: 3, values: [50], type: .staticType)
        e.ctx.insert(RecordModel(exercise: "Pull-ups", count: 50, unit: .km, date: clock))
        logOne(e)
        XCTAssertEqual(try records(e).filter { $0.unit == .reps }.map(\.count), [12])
    }

    func testFreeUserAtLimitGetsUnsavedEvent() throws {
        let e = try makeEnv()
        pastSets(e, values: [10])
        fillRecords(e, count: 10)
        logOne(e)
        XCTAssertEqual(try records(e).count, 10)
        XCTAssertEqual(e.vm.lastRecord,
                       RecordEvent(exercise: "Pull-ups", value: 12, unit: .reps, saved: false))
    }

    func testFreeUserAtLimitStillUpdatesExistingRecord() throws {
        let e = try makeEnv()
        fillRecords(e, count: 9)
        e.ctx.insert(RecordModel(exercise: "Pull-ups", count: 9, unit: .reps, date: clock))
        logOne(e)
        XCTAssertEqual(try records(e).count, 10)
        XCTAssertEqual(try records(e).first { $0.exercise == "Pull-ups" }?.count, 12)
        XCTAssertEqual(e.vm.lastRecord?.saved, true)
    }

    func testProUserCreatesRecordPastLimit() throws {
        let e = try makeEnv()
        e.vm.isPro = true
        pastSets(e, values: [10])
        fillRecords(e, count: 10)
        logOne(e)
        XCTAssertEqual(try records(e).count, 11)
        XCTAssertEqual(e.vm.lastRecord?.saved, true)
    }

    func testLongerHoldCreatesSecondsRecord() throws {
        let e = try makeEnv()
        pastSets(e, "Plank", values: [50], type: .staticType)
        let ex = add(e, "Plank", reps: 45, type: .staticType)
        e.vm.logHold(in: WorkoutCard.makeCards(from: [ex])[0], seconds: 62, isLastCard: false)
        let record = try XCTUnwrap(records(e).first)
        XCTAssertEqual(record.count, 62)
        XCTAssertEqual(record.unit, .sec)
        XCTAssertEqual(e.vm.lastRecord,
                       RecordEvent(exercise: "Plank", value: 62, unit: .sec, saved: true))
    }

    func testSessionMakesNoRecord() throws {
        let e = try makeEnv()
        e.ctx.insert(RecordModel(exercise: "Warmup", count: 0, unit: .reps, date: clock))
        logOne(e, "Warmup", reps: 15, type: .warmup)
        XCTAssertEqual(try records(e).map(\.count), [0])
        XCTAssertNil(e.vm.lastRecord)
    }

    func testEditingARecordByHandClearsAutomaticMark() async throws {
        let e = try makeEnv()
        let record = RecordModel(exercise: "Pull-ups", count: 12, unit: .reps, date: clock,
                                 isAutomatic: true)
        e.ctx.insert(record)
        RecordsViewModel(repository: RecordsRepository(context: e.ctx)).updateRecord(
            recordToUpdate: record,
            submitedForm: RecordSubmitResult(exercise: "Pull-ups", count: 14, units: .reps))
        XCTAssertFalse(record.isAutomatic)
        // updateRecord saves in a Task; let it finish while the container is alive.
        try await Task.sleep(for: .milliseconds(50))
        withExtendedLifetime(e.container) {}
    }

    func testMovingAGoalToRecordsClearsAutomaticMark() async throws {
        let e = try makeEnv()
        let record = RecordModel(exercise: "Pull-ups", count: 12, unit: .reps, date: clock,
                                 isAutomatic: true)
        e.ctx.insert(record)
        let goals = GoalsViewModel(repository: GoalsRepository(context: e.ctx),
                                   recordsRepository: RecordsRepository(context: e.ctx))
        try await goals.moveToRecords(goal: Goal(name: "Pull-ups", count: 20, targetCount: 20, unit: .reps))
        XCTAssertEqual(record.count, 20)
        XCTAssertFalse(record.isAutomatic)
        withExtendedLifetime(e.container) {}
    }

    /// An exercise without a day can only come from sync.
    private func orphan(_ e: Env, reps: Int, setsDone: Int = 0) -> TrainingExercise {
        let ex = add(e, sets: 3, reps: reps)
        ex.setsDone = setsDone
        ex.trainingDay = nil
        return ex
    }

    func testOrphanExerciseIsNotLogged() throws {
        let e = try makeEnv()
        let ex = orphan(e, reps: 10)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testOrphanExerciseIsNotCountedInHistory() throws {
        let e = try makeEnv()
        pastDay(e, daysAgo: 1, reps: 8)
        _ = orphan(e, reps: 50, setsDone: 1)
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        // With the orphan's 50 in the history, 10 would not be a new best.
        XCTAssertEqual(e.vm.lastRecord?.value, 10)
    }

    func testElapsedClockFormats() {
        XCTAssertEqual(0.elapsedClock, "0:00")
        XCTAssertEqual(1122.elapsedClock, "18:42")
        XCTAssertEqual(3599.elapsedClock, "59:59")
        XCTAssertEqual(3600.elapsedClock, "1:00:00")
        XCTAssertEqual(4325.elapsedClock, "1:12:05")
        XCTAssertEqual((-5).elapsedClock, "0:00")
    }

    // MARK: - Rest left over from another workout

    func testLoggedRestIsTaggedWithItsDay() throws {
        let e = try makeEnv()
        let card = WorkoutCard.makeCards(from: [add(e)])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(e.timer.dayKey, DayKey.string(for: e.day.date))
    }

    func testOpeningSameDayKeepsRunningRest() throws {
        let e = try makeEnv()
        let card = WorkoutCard.makeCards(from: [add(e)])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        e.vm.dropStaleRest(for: e.day, now: clock)
        XCTAssertTrue(e.timer.isRunning(at: clock))
    }

    func testOpeningSameDayDropsExpiredRest() throws {
        let e = try makeEnv()
        let card = WorkoutCard.makeCards(from: [add(e)])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        e.vm.dropStaleRest(for: e.day, now: clock.addingTimeInterval(91))
        XCTAssertNil(e.timer.endsAt)
    }

    func testOpeningAnotherDayDropsRunningRest() throws {
        let e = try makeEnv()
        let card = WorkoutCard.makeCards(from: [add(e)])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        let other = TrainingDay(date: Calendar.current.date(byAdding: .day, value: 1, to: e.day.date)!)
        e.ctx.insert(other)
        e.vm.dropStaleRest(for: other, now: clock)
        XCTAssertNil(e.timer.endsAt)
    }

    func testRestWithoutDayIsDropped() throws {
        let e = try makeEnv()
        // A rest saved by an older version has no day.
        e.timer.start(seconds: 90, exerciseName: "Dips")
        e.vm.dropStaleRest(for: e.day, now: clock)
        XCTAssertNil(e.timer.endsAt)
    }
}
