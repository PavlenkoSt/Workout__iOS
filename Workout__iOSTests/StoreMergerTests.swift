import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class StoreMergerTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }

    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private var t1: Date { t0.addingTimeInterval(60) }
    private var t2: Date { t0.addingTimeInterval(120) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try TestModelContainer.make()
    }

    private func date(day: Int, hour: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @discardableResult
    private func addDay(_ date: Date, createdAt: Date, exercises: [String] = []) -> TrainingDay {
        let day = TrainingDay(date: date)
        day.createdAt = createdAt
        ctx.insert(day)
        for (order, name) in exercises.enumerated() {
            addExercise(name, order: order, to: day)
        }
        return day
    }

    @discardableResult
    private func addExercise(_ name: String = "Dips", order: Int = 0, sets: Int = 3, setsDone: Int = 0,
                             to day: TrainingDay) -> TrainingExercise {
        let exercise = TrainingExercise(name: name, order: order, sets: sets, reps: 10, rest: 90,
                                        setsDone: setsDone, trainingDay: day, type: .dynamic)
        ctx.insert(exercise)
        return exercise
    }

    private func addLog(_ index: Int, at loggedAt: Date, value: Int = 10, to exercise: TrainingExercise) {
        ctx.insert(SetLog(index: index, value: value, loggedAt: loggedAt, exercise: exercise))
    }

    private func addRecord(_ name: String, _ count: Int, at date: Date? = nil, automatic: Bool) {
        ctx.insert(RecordModel(exercise: name, count: count, unit: .reps, date: date ?? t0,
                               isAutomatic: automatic))
    }

    private func merge() throws -> MergeReport {
        try ctx.save()
        return try StoreMerger.run(in: ctx)
    }

    private func fetch<T: PersistentModel>(_ type: T.Type) throws -> [T] {
        try ctx.fetch(FetchDescriptor<T>())
    }

    private func names(_ day: TrainingDay) -> [String] {
        day.exercises.sorted { $0.order < $1.order }.map(\.name)
    }

    func test_duplicateDays_mergeIntoEarliestCreated() throws {
        let a = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups", "Dips"])
        let b = addDay(date(day: 20, hour: 15), createdAt: t1, exercises: ["Squats"])

        // Run 1 only moves: the loser had exercises, so it stays.
        let first = try merge()

        XCTAssertEqual(first, MergeReport(movedExercises: 1))
        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)
        XCTAssertEqual(names(a), ["Pull-ups", "Dips", "Squats"])
        XCTAssertEqual(a.exercises.map(\.order).sorted(), [0, 1, 2])
        XCTAssertTrue(b.exercises.isEmpty)
        XCTAssertFalse(ctx.hasChanges)

        // Run 2 deletes the day that is now empty.
        let second = try StoreMerger.run(in: ctx)

        XCTAssertEqual(second, MergeReport(mergedDays: 1))
        let days = try fetch(TrainingDay.self)
        XCTAssertEqual(days.map(\.persistentModelID), [a.persistentModelID])
        XCTAssertEqual(names(days[0]), ["Pull-ups", "Dips", "Squats"])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 3)
        XCTAssertFalse(ctx.hasChanges)
    }

    func test_emptyEarliestDay_receivesExercises() throws {
        let a = addDay(date(day: 20), createdAt: t0)
        addDay(date(day: 20), createdAt: t1, exercises: ["Pull-ups"])

        XCTAssertEqual(try merge(), MergeReport(movedExercises: 1))
        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)
        XCTAssertEqual(names(a), ["Pull-ups"])

        XCTAssertEqual(try StoreMerger.run(in: ctx), MergeReport(mergedDays: 1))
        let days = try fetch(TrainingDay.self)
        XCTAssertEqual(days.map(\.persistentModelID), [a.persistentModelID])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 1)
    }

    func test_alreadyEmptyDuplicate_isDeletedInFirstRun() throws {
        let a = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups"])
        addDay(date(day: 20), createdAt: t1)

        XCTAssertEqual(try merge(), MergeReport(mergedDays: 1))
        XCTAssertEqual(try fetch(TrainingDay.self).map(\.persistentModelID), [a.persistentModelID])
    }

    func test_sameCreatedAt_dayWithMoreExercisesSurvives() throws {
        addDay(date(day: 20), createdAt: t0, exercises: ["Squats"])
        let fuller = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups", "Dips"])

        _ = try merge()
        _ = try StoreMerger.run(in: ctx)

        let days = try fetch(TrainingDay.self)
        XCTAssertEqual(days.map(\.persistentModelID), [fuller.persistentModelID])
        XCTAssertEqual(names(days[0]), ["Pull-ups", "Dips", "Squats"])
    }

    func test_sameCreatedAtAndCount_smallestSignatureSurvives() throws {
        addDay(date(day: 20), createdAt: t0, exercises: ["Squats"])
        let smaller = addDay(date(day: 20), createdAt: t0, exercises: ["Dips"])

        _ = try merge()
        _ = try StoreMerger.run(in: ctx)

        let days = try fetch(TrainingDay.self)
        XCTAssertEqual(days.map(\.persistentModelID), [smaller.persistentModelID])
        XCTAssertEqual(names(days[0]), ["Dips", "Squats"])
    }

    func test_differentDates_untouched() throws {
        addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups"])
        addDay(date(day: 21), createdAt: t1, exercises: ["Dips"])

        let report = try merge()

        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)
        XCTAssertTrue(report.isEmpty)
    }

    func test_duplicateSetLogs_keepEarliest_andFixSetsDone() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let exercise = addExercise(sets: 3, setsDone: 1, to: day)
        addLog(0, at: t1, to: exercise)
        addLog(0, at: t0, to: exercise)
        addLog(1, at: t2, to: exercise)

        let report = try merge()

        let logs = try fetch(SetLog.self).sorted { $0.index < $1.index }
        XCTAssertEqual(logs.map(\.index), [0, 1])
        XCTAssertEqual(logs.first?.loggedAt, t0)
        XCTAssertEqual(exercise.setsDone, 2)
        XCTAssertEqual(report, MergeReport(removedSetLogs: 1, fixedSetsDone: 1))
        XCTAssertFalse(ctx.hasChanges)
    }

    func test_duplicateSetLogs_sameTime_keepSmallestValue() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let exercise = addExercise(to: day)
        addLog(0, at: t0, value: 12, to: exercise)
        addLog(0, at: t0, value: 8, to: exercise)

        _ = try merge()

        XCTAssertEqual(try fetch(SetLog.self).map(\.value), [8])
    }

    func test_setsDoneOnlyFix_isSaved() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let exercise = addExercise(sets: 3, setsDone: 1, to: day)
        addLog(0, at: t0, to: exercise)
        addLog(1, at: t1, to: exercise)

        let report = try merge()

        XCTAssertEqual(report, MergeReport(fixedSetsDone: 1))
        let saved = try ModelContext(container).fetch(FetchDescriptor<TrainingExercise>())
        XCTAssertEqual(saved.map(\.setsDone), [2])
    }

    func test_setsDone_neverAboveSets() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let exercise = addExercise(sets: 2, to: day)
        for index in 0..<3 { addLog(index, at: t0, to: exercise) }

        _ = try merge()

        XCTAssertEqual(exercise.setsDone, 2)
    }

    func test_automaticRecords_keepHighest() throws {
        addRecord("Pull-ups", 12, automatic: true)
        addRecord(" pull-ups ", 15, automatic: true)

        let report = try merge()

        XCTAssertEqual(try fetch(RecordModel.self).map(\.count), [15])
        XCTAssertEqual(report, MergeReport(mergedRecords: 1))
    }

    func test_automaticRecords_sameCount_keepEarliest() throws {
        addRecord("Pull-ups", 12, at: t1, automatic: true)
        addRecord("Pull-ups", 12, at: t0, automatic: true)

        _ = try merge()

        XCTAssertEqual(try fetch(RecordModel.self).map(\.date), [t0])
    }

    func test_manualRecords_neverMerged() throws {
        addRecord("Pull-ups", 12, automatic: false)
        addRecord("Pull-ups", 15, automatic: false)

        let report = try merge()

        XCTAssertEqual(try fetch(RecordModel.self).map(\.count).sorted(), [12, 15])
        XCTAssertTrue(report.isEmpty)
    }

    func test_orphans_notDeleted() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let orphanExercise = addExercise(to: day)
        orphanExercise.trainingDay = nil
        let parent = addExercise("Rows", to: day)
        let orphanLog = SetLog(index: 0, value: 5, loggedAt: t0, exercise: parent)
        ctx.insert(orphanLog)
        orphanLog.exercise = nil
        let preset = Preset(name: "Upper")
        ctx.insert(preset)
        let orphanPresetExercise = PresetExercise(name: "Dips", sets: 3, reps: 10, rest: 90,
                                                  preset: preset, type: .dynamic)
        ctx.insert(orphanPresetExercise)
        orphanPresetExercise.preset = nil

        _ = try merge()

        XCTAssertEqual(try fetch(TrainingExercise.self).count, 2)
        XCTAssertEqual(try fetch(SetLog.self).count, 1)
        XCTAssertEqual(try fetch(PresetExercise.self).count, 1)
    }

    func test_runAfterTheMergeSettled_isNoOp() throws {
        addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups", "Dips"])
        addDay(date(day: 20, hour: 15), createdAt: t1, exercises: ["Squats"])
        _ = try merge()
        _ = try StoreMerger.run(in: ctx)

        XCTAssertTrue(try StoreMerger.run(in: ctx).isEmpty)
        XCTAssertFalse(ctx.hasChanges)
    }
}
