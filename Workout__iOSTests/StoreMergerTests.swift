import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class StoreMergerTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }
    private var markers: FakeMarkers!

    private final class FakeMarkers: EmptyDayMarkers {
        var emptyLoserSince: [String: Date] = [:]
    }

    private let hour: TimeInterval = 3600

    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private var t1: Date { t0.addingTimeInterval(60) }
    private var t2: Date { t0.addingTimeInterval(120) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try TestModelContainer.make()
        markers = FakeMarkers()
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

    /// Saves, then runs the pass `hours` (and `seconds`) after `t0`.
    private func merge(hours: Double = 0, seconds: Double = 0) throws -> MergeReport {
        try ctx.save()
        return try StoreMerger.run(in: ctx, markers: markers,
                                   now: t0.addingTimeInterval(hours * hour + seconds))
    }

    private func dayIDs() throws -> Set<PersistentIdentifier> {
        Set(try fetch(TrainingDay.self).map(\.persistentModelID))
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
        XCTAssertEqual(try merge(), MergeReport(movedExercises: 1))

        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)
        XCTAssertEqual(names(a), ["Pull-ups", "Dips", "Squats"])
        XCTAssertEqual(a.exercises.map(\.order).sorted(), [0, 1, 2])
        XCTAssertTrue(b.exercises.isEmpty)
        XCTAssertFalse(ctx.hasChanges)
        XCTAssertTrue(markers.emptyLoserSince.isEmpty)

        // The moved-from loser follows the 24 h rule from the first run that sees it empty.
        XCTAssertTrue(try merge(hours: 1).isEmpty)
        XCTAssertTrue(try merge(hours: 24).isEmpty)
        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)

        XCTAssertEqual(try merge(hours: 25, seconds: 1), MergeReport(mergedDays: 1))
        XCTAssertEqual(try dayIDs(), [a.persistentModelID])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 3)
        XCTAssertTrue(markers.emptyLoserSince.isEmpty)
        XCTAssertFalse(ctx.hasChanges)
    }

    func test_emptyEarliestDay_receivesExercises() throws {
        let a = addDay(date(day: 20), createdAt: t0)
        addDay(date(day: 20), createdAt: t1, exercises: ["Pull-ups"])

        XCTAssertEqual(try merge(), MergeReport(movedExercises: 1))
        XCTAssertEqual(names(a), ["Pull-ups"])

        XCTAssertTrue(try merge().isEmpty)
        XCTAssertEqual(try merge(hours: 24, seconds: 1), MergeReport(mergedDays: 1))
        XCTAssertEqual(try dayIDs(), [a.persistentModelID])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 1)
    }

    func test_emptyLoser_isDeletedOnlyAfter24Hours() throws {
        let a = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups"])
        let b = addDay(date(day: 20), createdAt: t1)

        XCTAssertTrue(try merge().isEmpty)
        XCTAssertEqual(try dayIDs(), [a.persistentModelID, b.persistentModelID])
        XCTAssertEqual(Array(markers.emptyLoserSince.values), [t0])

        XCTAssertTrue(try merge(hours: 23).isEmpty)
        XCTAssertEqual(try dayIDs(), [a.persistentModelID, b.persistentModelID])
        XCTAssertEqual(Array(markers.emptyLoserSince.values), [t0], "the first sighting is kept")

        XCTAssertEqual(try merge(hours: 24, seconds: 1), MergeReport(mergedDays: 1))
        XCTAssertEqual(try dayIDs(), [a.persistentModelID])
        XCTAssertTrue(markers.emptyLoserSince.isEmpty)
    }

    func test_emptyLoserThatGetsAnExercise_losesItsMarker() throws {
        let a = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups"])
        let b = addDay(date(day: 20), createdAt: t1)
        _ = try merge()

        addExercise("Squats", to: b)

        XCTAssertEqual(try merge(hours: 1), MergeReport(movedExercises: 1))
        XCTAssertEqual(names(a), ["Pull-ups", "Squats"])
        XCTAssertTrue(markers.emptyLoserSince.isEmpty)

        // 24 h after the first sighting, the clock has restarted: no delete.
        XCTAssertTrue(try merge(hours: 25).isEmpty)
        XCTAssertEqual(try dayIDs(), [a.persistentModelID, b.persistentModelID])
    }

    func test_markerOfAGoneDay_isRemoved() throws {
        addDay(date(day: 20), createdAt: t0)
        let b = addDay(date(day: 20), createdAt: t1)
        _ = try merge()
        XCTAssertEqual(markers.emptyLoserSince.count, 1)

        ctx.delete(b)
        _ = try merge(hours: 1)

        XCTAssertTrue(markers.emptyLoserSince.isEmpty)
    }

    func test_threeDays_appendInRankOrder_andCountOnlyMoves() throws {
        let a = addDay(date(day: 20), createdAt: t0, exercises: ["Pull-ups"])
        let b = addDay(date(day: 20), createdAt: t1)
        let c = addDay(date(day: 20), createdAt: t2, exercises: ["Dips", "Squats"])

        XCTAssertEqual(try merge(), MergeReport(movedExercises: 2))

        XCTAssertEqual(names(a), ["Pull-ups", "Dips", "Squats"])
        XCTAssertEqual(a.exercises.map(\.order).sorted(), [0, 1, 2])
        XCTAssertEqual(try dayIDs(), [a, b, c].reduce(into: []) { $0.insert($1.persistentModelID) })
        XCTAssertEqual(markers.emptyLoserSince.count, 1, "only the day that was empty at the start")
    }

    /// A marker must still match its day after a relaunch, or the day is never deleted.
    func test_marker_survivesReopeningTheStore() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("merge.store")
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        func open() throws -> ModelContainer {
            try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        }
        do {
            let first = try open()
            for createdAt in [t0, t1] {
                let day = TrainingDay(date: date(day: 20))
                day.createdAt = createdAt
                first.mainContext.insert(day)
            }
            try first.mainContext.save()
            _ = try StoreMerger.run(in: first.mainContext,
                                    markers: UserDefaultsEmptyDayMarkers(defaults: defaults), now: t0)
        }

        let second = try open()
        let report = try StoreMerger.run(in: second.mainContext,
                                         markers: UserDefaultsEmptyDayMarkers(defaults: defaults),
                                         now: t0.addingTimeInterval(25 * hour))

        XCTAssertEqual(report, MergeReport(mergedDays: 1))
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<TrainingDay>()), 1)
    }

    /// The exercise count is not part of the ranking, and the survivor stays the survivor
    /// on later runs: pre-migration days all have the same `createdAt`.
    func test_sameCreatedAt_smallestSignatureSurvives_andStaysSurvivor() throws {
        let larger = addDay(date(day: 20), createdAt: t0, exercises: ["Squats", "Pull-ups"])
        let smaller = addDay(date(day: 20), createdAt: t0, exercises: ["Dips"])

        XCTAssertEqual(try merge(), MergeReport(movedExercises: 2))
        XCTAssertEqual(names(smaller), ["Dips", "Squats", "Pull-ups"])

        XCTAssertTrue(try merge().isEmpty)
        XCTAssertEqual(names(smaller), ["Dips", "Squats", "Pull-ups"])
        XCTAssertTrue(larger.exercises.isEmpty)

        XCTAssertEqual(try merge(hours: 24, seconds: 1), MergeReport(mergedDays: 1))
        XCTAssertEqual(try dayIDs(), [smaller.persistentModelID])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 3)
    }

    func test_sameCreatedAt_nonEmptyDayBeatsAnEmptyOne() throws {
        addDay(date(day: 20), createdAt: t0)
        let full = addDay(date(day: 20), createdAt: t0, exercises: ["Dips"])

        XCTAssertTrue(try merge().isEmpty)
        XCTAssertEqual(try merge(hours: 24, seconds: 1), MergeReport(mergedDays: 1))
        XCTAssertEqual(try dayIDs(), [full.persistentModelID])
        XCTAssertEqual(names(full), ["Dips"])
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
        _ = try merge()
        XCTAssertEqual(try merge(hours: 25), MergeReport(mergedDays: 1))

        XCTAssertTrue(try merge(hours: 26).isEmpty)
        XCTAssertFalse(ctx.hasChanges)
    }

    /// With `.nullify`, a day delete (from the merger here or from sync) leaves an exercise that
    /// still points at the day as an orphan instead of deleting it.
    func test_deletingADay_leavesItsExercisesAsOrphans() throws {
        let day = addDay(date(day: 20), createdAt: t0)
        let exercise = addExercise("Dips", to: day)
        addLog(0, at: t0, to: exercise)
        try ctx.save()

        ctx.delete(day)
        try ctx.save()

        XCTAssertEqual(try fetch(TrainingDay.self).count, 0)
        let exercises = try fetch(TrainingExercise.self)
        XCTAssertEqual(exercises.count, 1)
        XCTAssertNil(exercises.first?.trainingDay)
        XCTAssertEqual(try fetch(SetLog.self).count, 1)
    }

    // MARK: - Enrollments

    @discardableResult
    private func addProgramRow(_ e: ProgramEnrollment, session: Int, setsDone: Int = 0,
                               to day: TrainingDay) -> TrainingExercise {
        let row = addExercise("Dead hang", order: day.exercises.count, setsDone: setsDone, to: day)
        row.programEnrollmentID = e.id
        row.programSessionIndex = session
        return row
    }

    /// Two not-finished enrollments meet: the newer one stays, the older one stops. A replace
    /// on device A (stop X, start Y) can arrive in two batches on device B; keeping the newer
    /// one keeps Y even when X's stop has not arrived yet.
    func test_merge_twoActiveEnrollments_keepsNewer() throws {
        let now = date(day: 23, hour: 10)
        let older = ProgramEnrollment(programID: "first-pull-up", startDate: date(day: 21),
                                      weekdays: [1, 3, 5], createdAt: date(day: 23, hour: 10))
        let newer = ProgramEnrollment(programID: "first-pull-up", startDate: date(day: 21),
                                      weekdays: [1, 3, 5], createdAt: Calendar.current.date(
                                          byAdding: .minute, value: 5, to: date(day: 23, hour: 10))!)
        ctx.insert(older)
        ctx.insert(newer)
        let mon21 = addDay(date(day: 21), createdAt: t0)
        let wed23 = addDay(date(day: 23), createdAt: t0)
        let fri25 = addDay(date(day: 25), createdAt: t0)
        let mon28 = addDay(date(day: 28), createdAt: t0)
        let newerRows = [addProgramRow(newer, session: 1, to: wed23),
                         addProgramRow(newer, session: 2, to: fri25)]
        let pastOlder = addProgramRow(older, session: 0, to: mon21)
        let startedOlder = addProgramRow(older, session: 1, setsDone: 1, to: wed23)
        let startedSibling = addProgramRow(older, session: 1, to: wed23)
        addProgramRow(older, session: 2, to: fri25)
        addProgramRow(older, session: 3, to: mon28)
        let user = addExercise("Curls", order: 9, to: fri25)
        try ctx.save()

        let report = try StoreMerger.run(in: ctx, markers: markers, now: now)

        XCTAssertEqual(report, MergeReport(enrollmentsFinished: 1))
        XCTAssertFalse(newer.isFinished)
        XCTAssertFalse(newer.isPaused)
        XCTAssertTrue(older.isFinished)
        XCTAssertTrue(older.isPaused, "the same state as a stop")
        let left = Set(try fetch(TrainingExercise.self).map(\.persistentModelID))
        let expected = Set((newerRows + [pastOlder, startedOlder, startedSibling, user]).map(\.persistentModelID))
        XCTAssertEqual(left, expected)
        XCTAssertEqual(fri25.exercises.count, 2)
        // A second run changes nothing.
        XCTAssertTrue(try StoreMerger.run(in: ctx, markers: markers, now: now).isEmpty)
    }

    /// A complete enrollment that no device marked finished yet must not win over a new program.
    func test_merge_completeOlder_doesNotStopNewProgram() throws {
        let now = date(day: 23, hour: 10)
        let complete = ProgramEnrollment(programID: "first-pull-up", startDate: date(day: 1),
                                         weekdays: [1, 3, 5], createdAt: date(day: 1, hour: 10))
        let new = ProgramEnrollment(programID: "push-up-builder", startDate: date(day: 23),
                                    weekdays: [1, 3, 5], createdAt: now)
        ctx.insert(complete)
        ctx.insert(new)
        let past = addDay(date(day: 21), createdAt: t0)
        for session in 0..<18 { addProgramRow(complete, session: session, setsDone: 1, to: past) }
        let wed23 = addDay(date(day: 23), createdAt: t0)
        let fri25 = addDay(date(day: 25), createdAt: t0)
        let newRows = [addProgramRow(new, session: 0, to: wed23), addProgramRow(new, session: 1, to: fri25)]
        try ctx.save()

        let report = try StoreMerger.run(in: ctx, markers: markers, now: now)

        XCTAssertEqual(report, MergeReport(enrollmentsFinished: 1))
        XCTAssertTrue(complete.isFinished)
        XCTAssertFalse(complete.isPaused, "can still show Program complete")
        XCTAssertFalse(new.isFinished)
        XCTAssertFalse(new.isPaused)
        let left = Set(try fetch(TrainingExercise.self).map(\.persistentModelID))
        XCTAssertTrue(Set(newRows.map(\.persistentModelID)).isSubset(of: left))
        XCTAssertEqual(left.count, 18 + 2)
        XCTAssertTrue(try StoreMerger.run(in: ctx, markers: markers, now: now).isEmpty)
    }

    func test_merge_sameCreatedAt_keepsSmallerID() throws {
        let created = date(day: 23, hour: 10)
        let a = ProgramEnrollment(programID: "first-pull-up", startDate: created, weekdays: [1], createdAt: created)
        let b = ProgramEnrollment(programID: "push-up-builder", startDate: created, weekdays: [1], createdAt: created)
        ctx.insert(a)
        ctx.insert(b)
        try ctx.save()

        let report = try StoreMerger.run(in: ctx, markers: markers, now: created)

        XCTAssertEqual(report.enrollmentsFinished, 1)
        let keep = a.id.uuidString < b.id.uuidString ? a : b
        let stop = keep === a ? b : a
        XCTAssertFalse(keep.isFinished)
        XCTAssertTrue(stop.isFinished)
    }
}
