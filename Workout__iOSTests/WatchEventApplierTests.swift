import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class WatchEventApplierTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext!
    private var defaults: UserDefaults!
    private var suiteNames: [String] = []
    private var timer: RestTimer!
    private var workout: WorkoutViewModel!
    private var gtg: GtgViewModel!
    private var marks: WatchWorkoutMarks!
    private var removedDays: [String] = []
    private var applier: WatchEventApplier!
    private var day: TrainingDay!

    private let clock = Date(timeIntervalSince1970: 1_800_000_000)
    private let eventTime = Date(timeIntervalSince1970: 1_799_999_000)

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
        ctx = container.mainContext
        defaults = makeDefaults()
        let clockValue = clock
        timer = RestTimer(defaults: makeDefaults(),
                          notifier: FakeNotifier(), now: { clockValue })
        workout = WorkoutViewModel(repository: TrainingRepository(context: ctx), restTimer: timer)
        gtg = GtgViewModel(repository: GtgRepository(context: ctx), reminders: nil, now: { clockValue })
        marks = WatchWorkoutMarks(defaults: defaults)
        removedDays = []
        applier = WatchEventApplier(context: ctx, workout: workout, gtg: gtg, marks: marks,
                                    removeHealthWorkout: { [unowned self] in self.removedDays.append($0) },
                                    defaults: defaults)
        day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
    }

    override func tearDown() {
        suiteNames.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        suiteNames = []
        super.tearDown()
    }

    private func makeDefaults() -> UserDefaults {
        let name = "WatchEventApplierTests-\(UUID().uuidString)"
        suiteNames.append(name)
        return UserDefaults(suiteName: name)!
    }

    @discardableResult
    private func add(_ name: String = "Dips", sets: Int = 3, reps: Int = 10,
                     type: ExerciseType = .dynamic) throws -> TrainingExercise {
        let ex = TrainingExercise(name: name, sets: sets, reps: reps, rest: 90, trainingDay: day, type: type)
        ctx.insert(ex)
        try ctx.save()
        return ex
    }

    private func id(_ ex: TrainingExercise) throws -> String {
        try XCTUnwrap(WatchIDs.string(for: ex.persistentModelID))
    }

    private func event(_ kind: WatchEvent.Kind, id: UUID = UUID()) -> WatchEvent {
        WatchEvent(eventID: id, at: eventTime, kind: kind)
    }

    // MARK: Logs

    func test_logSet_onNextStep_logsWithEventTime_withoutRest() throws {
        let ex = try add()
        XCTAssertTrue(applier.apply(event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 12))))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(ex.setLogs.map(\.value), [12])
        XCTAssertEqual(ex.setLogs.first?.loggedAt, eventTime)
        XCTAssertFalse(timer.isRunning(at: clock))
    }

    /// A logged set of "Dips" yesterday, so a better set today is a record.
    private func addPastDips(value: Int) throws {
        let past = TrainingDay(date: Date().startOfDay.addingTimeInterval(-86_400))
        ctx.insert(past)
        let ex = TrainingExercise(name: "Dips", sets: 1, reps: value, rest: 90, trainingDay: past, type: .dynamic)
        ctx.insert(ex)
        try ctx.save()
        try TrainingRepository(context: ctx).logSet(for: ex, value: value)
    }

    func test_logSet_runsRecordDetection() throws {
        try addPastDips(value: 8)
        let ex = try add()
        workout.isPro = true
        applier.apply(event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 12)))
        XCTAssertEqual(RecordsRepository(context: ctx).getRecordByExercise("Dips", unit: .reps)?.count, 12)
    }

    func test_logSet_recordTakesTheEventTime() throws {
        try addPastDips(value: 8)
        let ex = try add()
        workout.isPro = true
        applier.apply(event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 12)))
        XCTAssertEqual(RecordsRepository(context: ctx).getRecordByExercise("Dips", unit: .reps)?.date, eventTime)
    }

    func test_logSet_forAHoldCard_isSkippedAndRecorded() throws {
        let ex = try add("Plank", reps: 30, type: .staticType)
        let e = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 30))
        XCTAssertFalse(applier.apply(e))
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(appliedIDs.contains(e.eventID.uuidString))
    }

    func test_sameEventTwice_appliesOnce() throws {
        let ex = try add()
        let e = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 10))
        XCTAssertTrue(applier.apply(e))
        // Even a step that would now match must not take a repeated event.
        XCTAssertFalse(applier.apply(WatchEvent(eventID: e.eventID, at: e.at,
                                                kind: .logSet(exerciseID: try id(ex), stepIndex: 1, value: 10))))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func test_appliedIDsSurviveANewApplier() throws {
        let ex = try add()
        let e = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 10))
        applier.apply(e)
        let other = WatchEventApplier(context: ctx, workout: workout, gtg: gtg, marks: marks,
                                      removeHealthWorkout: { _ in }, defaults: defaults)
        try TrainingRepository(context: ctx).undoLastSet(for: ex)
        XCTAssertFalse(other.apply(e))
        XCTAssertEqual(ex.setsDone, 0)
    }

    func test_stepAlreadyLoggedOnPhone_isSkipped() throws {
        let ex = try add()
        try TrainingRepository(context: ctx).logSet(for: ex, value: 10)
        XCTAssertFalse(applier.apply(event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 10))))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func test_lateEventForAFutureStep_isSkipped() throws {
        let ex = try add()
        XCTAssertFalse(applier.apply(event(.logSet(exerciseID: try id(ex), stepIndex: 2, value: 10))))
        XCTAssertEqual(ex.setsDone, 0)
    }

    func test_deletedExercise_returnsFalse() throws {
        let ex = try add()
        let exerciseID = try id(ex)
        ctx.delete(ex)
        try ctx.save()
        XCTAssertFalse(applier.apply(event(.logSet(exerciseID: exerciseID, stepIndex: 0, value: 10))))
        XCTAssertFalse(applier.apply(event(.undo(exerciseID: exerciseID, stepIndex: 0))))
    }

    func test_garbageExerciseID_returnsFalse() {
        XCTAssertFalse(applier.apply(event(.logSet(exerciseID: "not-an-id", stepIndex: 0, value: 10))))
    }

    func test_logHold_writesSeconds() throws {
        let ex = try add("Plank", reps: 30, type: .staticType)
        XCTAssertTrue(applier.apply(event(.logHold(exerciseID: try id(ex), stepIndex: 0, seconds: 37))))
        XCTAssertEqual(ex.setLogs.map(\.value), [37])
        XCTAssertEqual(ex.setLogs.first?.loggedAt, eventTime)
        XCTAssertFalse(timer.isRunning(at: clock))
    }

    // MARK: Undo

    func test_undo_onlyForTheLastDoneStep() throws {
        let ex = try add()
        let exerciseID = try id(ex)
        applier.apply(event(.logSet(exerciseID: exerciseID, stepIndex: 0, value: 10)))
        applier.apply(event(.logSet(exerciseID: exerciseID, stepIndex: 1, value: 11)))
        XCTAssertFalse(applier.apply(event(.undo(exerciseID: exerciseID, stepIndex: 0))))
        XCTAssertEqual(ex.setsDone, 2)
        XCTAssertTrue(applier.apply(event(.undo(exerciseID: exerciseID, stepIndex: 1))))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(ex.setLogs.map(\.value), [10])
    }

    func test_undo_takesBackTheRecord() throws {
        try addPastDips(value: 8)
        let ex = try add()
        workout.isPro = true
        let exerciseID = try id(ex)
        applier.apply(event(.logSet(exerciseID: exerciseID, stepIndex: 0, value: 12)))
        XCTAssertNotNil(RecordsRepository(context: ctx).getRecordByExercise("Dips", unit: .reps))
        applier.apply(event(.undo(exerciseID: exerciseID, stepIndex: 0)))
        XCTAssertNil(RecordsRepository(context: ctx).getRecordByExercise("Dips", unit: .reps))
    }

    // MARK: GtG

    func test_gtgLog_addsASetWithEventTime() throws {
        let plan = GtgPlan(name: "Push-ups", unit: .reps, perSet: 5)
        ctx.insert(plan)
        try ctx.save()
        XCTAssertTrue(applier.apply(event(.gtgLog(planID: plan.id.uuidString, value: 7))))
        XCTAssertEqual(plan.sets.map(\.value), [7])
        XCTAssertEqual(plan.sets.first?.loggedAt, eventTime)
    }

    func test_gtgLog_pausedPlan_isSkipped() throws {
        let plan = GtgPlan(name: "Push-ups", unit: .reps, perSet: 5, isActive: false)
        ctx.insert(plan)
        try ctx.save()
        XCTAssertFalse(applier.apply(event(.gtgLog(planID: plan.id.uuidString, value: 7))))
        XCTAssertTrue(plan.sets.isEmpty)
    }

    func test_gtgLog_unknownPlan_returnsFalse() {
        XCTAssertFalse(applier.apply(event(.gtgLog(planID: UUID().uuidString, value: 7))))
        XCTAssertFalse(applier.apply(event(.gtgLog(planID: "nope", value: 7))))
    }

    // MARK: Workout marks

    func test_workoutStarted_marksTheDay() {
        XCTAssertTrue(applier.apply(event(.workoutStarted(dayKey: "2026-12-23"))))
        XCTAssertTrue(marks.isRecordedOnWatch(dayKey: "2026-12-23", now: eventTime.addingTimeInterval(60)))
        XCTAssertTrue(removedDays.isEmpty)
    }

    func test_workoutRecorded_marksAndRemovesHealthWorkout() {
        let kind = WatchEvent.Kind.workoutRecorded(dayKey: "2026-12-23", start: eventTime, end: eventTime)
        XCTAssertTrue(applier.apply(event(kind)))
        XCTAssertTrue(marks.isRecordedOnWatch(dayKey: "2026-12-23", now: eventTime.addingTimeInterval(86_400)))
        XCTAssertEqual(removedDays, ["2026-12-23"])
    }

    // MARK: Applied IDs

    private var appliedIDs: [String] { defaults.stringArray(forKey: "watch.appliedEventIDs") ?? [] }

    func test_permanentSkips_recordTheEventID() throws {
        let ex = try add()
        try TrainingRepository(context: ctx).logSet(for: ex, value: 10)
        let done = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 10))
        let unknown = event(.gtgLog(planID: UUID().uuidString, value: 7))
        applier.apply(done)
        applier.apply(unknown)
        XCTAssertEqual(appliedIDs, [done.eventID.uuidString, unknown.eventID.uuidString])
    }

    private struct SaveFailure: Error {}

    /// A GtG save that fails after the insert, as `GtgRepository.logSet` would: the retry adds one set, not two.
    func test_failedGtgSave_isRolledBack_soTheRetryAddsOneSet() throws {
        let plan = GtgPlan(name: "Push-ups", unit: .reps, perSet: 5)
        ctx.insert(plan)
        try ctx.save()
        let e = event(.gtgLog(planID: plan.id.uuidString, value: 7))
        XCTAssertFalse(applier.apply(e, handler: { [ctx] _ in
            let set = GtgSet(value: 7, loggedAt: Date())
            ctx!.insert(set)
            set.plan = plan
            throw SaveFailure()
        }))
        XCTAssertTrue(applier.apply(e))
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<GtgSet>()).count, 1)
        XCTAssertEqual(plan.sets.map(\.value), [7])
        XCTAssertEqual(plan.sets.first?.loggedAt, eventTime)
    }

    /// A set save that fails after the change, as `TrainingRepository.logSet` would: the retry logs
    /// one set and runs record detection.
    func test_failedSetSave_isRolledBack_soTheRetryLogsOnceWithRecord() throws {
        try addPastDips(value: 8)
        let ex = try add()
        workout.isPro = true
        let e = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 12))
        XCTAssertFalse(applier.apply(e, handler: { [ctx] _ in
            ctx!.insert(SetLog(index: ex.setsDone, value: 12, loggedAt: Date(), exercise: ex))
            ex.setsDone += 1
            throw SaveFailure()
        }))
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(applier.apply(e))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(ex.setLogs.map(\.value), [12])
        let logs = try ctx.fetch(FetchDescriptor<SetLog>()).filter { $0.exercise?.persistentModelID == ex.persistentModelID }
        XCTAssertEqual(logs.count, 1)
        XCTAssertEqual(RecordsRepository(context: ctx).getRecordByExercise("Dips", unit: .reps)?.count, 12)
    }

    func test_thrownError_doesNotRecordTheEventID_soARetryApplies() throws {
        struct Failure: Error {}
        let ex = try add()
        let e = event(.logSet(exerciseID: try id(ex), stepIndex: 0, value: 10))
        XCTAssertFalse(applier.apply(e, handler: { _ in throw Failure() }))
        XCTAssertTrue(appliedIDs.isEmpty)
        XCTAssertTrue(applier.apply(e))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(appliedIDs, [e.eventID.uuidString])
    }

    func test_appliedIDs_keepOnlyTheLast500() {
        let ids = (0..<501).map { _ in UUID() }
        for id in ids {
            applier.apply(event(.workoutStarted(dayKey: "2026-12-23"), id: id))
        }
        let stored = defaults.stringArray(forKey: "watch.appliedEventIDs") ?? []
        XCTAssertEqual(stored.count, 500)
        XCTAssertFalse(stored.contains(ids[0].uuidString))
        XCTAssertTrue(stored.contains(ids[500].uuidString))
        // The oldest id fell out, so it applies again.
        XCTAssertTrue(applier.apply(event(.workoutStarted(dayKey: "2026-12-23"), id: ids[0])))
        XCTAssertFalse(applier.apply(event(.workoutStarted(dayKey: "2026-12-23"), id: ids[500])))
    }
}

@MainActor
final class WatchWorkoutMarksTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var suiteNames: [String] = []

    override func tearDown() {
        suiteNames.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        suiteNames = []
        super.tearDown()
    }

    private func makeMarks() -> WatchWorkoutMarks {
        let name = "WatchWorkoutMarksTests-\(UUID().uuidString)"
        suiteNames.append(name)
        return WatchWorkoutMarks(defaults: UserDefaults(suiteName: name)!)
    }

    func test_started_expiresAfterSixHours() {
        let marks = makeMarks()
        marks.markStarted(dayKey: "d", at: start)
        XCTAssertTrue(marks.isRecordedOnWatch(dayKey: "d", now: start.addingTimeInterval(6 * 3600 - 1)))
        XCTAssertFalse(marks.isRecordedOnWatch(dayKey: "d", now: start.addingTimeInterval(6 * 3600 + 1)))
        XCTAssertFalse(marks.isRecordedOnWatch(dayKey: "other", now: start))
    }

    func test_recorded_expiresAfterThirtyDays() {
        let marks = makeMarks()
        marks.markRecorded(dayKey: "d", at: start)
        XCTAssertTrue(marks.isRecordedOnWatch(dayKey: "d", now: start.addingTimeInterval(29 * 86_400)))
        XCTAssertFalse(marks.isRecordedOnWatch(dayKey: "d", now: start.addingTimeInterval(31 * 86_400)))
    }

    func test_laterStart_doesNotShortenARecordedMark() {
        let marks = makeMarks()
        marks.markRecorded(dayKey: "d", at: start)
        marks.markStarted(dayKey: "d", at: start.addingTimeInterval(60))
        XCTAssertTrue(marks.isRecordedOnWatch(dayKey: "d", now: start.addingTimeInterval(86_400)))
    }
}
