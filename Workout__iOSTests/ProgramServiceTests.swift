import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class ProgramServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private var firstPullUp: Program { ProgramCatalog.program(id: "first-pull-up")! }
    private var pushUpBuilder: Program { ProgramCatalog.program(id: "push-up-builder")! }
    private var streetClassic: PlanWorkout { ProgramCatalog.workout(id: "street-classic")! }

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try TestModelContainer.make()
    }

    // MARK: - Helpers

    private func date(_ day: Int, month: Int = 12, year: Int = 2026, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Wed 2026-12-23 10:00 by default.
    private func service(now: Date? = nil) -> ProgramService {
        let fixed = now ?? date(23, hour: 10)
        return ProgramService(context: ctx, calendar: calendar, now: { fixed })
    }

    private func fetch<T: PersistentModel>(_ type: T.Type) throws -> [T] {
        try ctx.fetch(FetchDescriptor<T>())
    }

    private func tagged(_ e: ProgramEnrollment) throws -> [TrainingExercise] {
        try fetch(TrainingExercise.self).filter { $0.programEnrollmentID == e.id }
    }

    /// Session index → the start-of-day dates of the days that hold its rows.
    private func sessionDates(_ e: ProgramEnrollment) throws -> [Int: Set<Date>] {
        var result: [Int: Set<Date>] = [:]
        for row in try tagged(e) {
            guard let index = row.programSessionIndex, let day = row.trainingDay else { continue }
            result[index, default: []].insert(day.date)
        }
        return result
    }

    private func rows(of e: ProgramEnrollment, session: Int) throws -> [TrainingExercise] {
        try tagged(e).filter { $0.programSessionIndex == session }.sorted { $0.order < $1.order }
    }

    private func markDone(_ e: ProgramEnrollment, sessions: some Sequence<Int>) throws {
        for session in sessions {
            try rows(of: e, session: session).first!.setsDone = 1
        }
        try ctx.save()
    }

    private func days(on day: Date) throws -> [TrainingDay] {
        try fetch(TrainingDay.self).filter { $0.date == calendar.startOfDay(for: day) }
    }

    private func weekday(_ date: Date) -> Int {
        ProgramScheduler.weekday(of: date, calendar: calendar)
    }

    @discardableResult
    private func addUserDay(_ date: Date, exercises: [String]) throws -> TrainingDay {
        let day = TrainingDay(date: calendar.startOfDay(for: date))
        ctx.insert(day)
        for (order, name) in exercises.enumerated() {
            ctx.insert(TrainingExercise(name: name, order: order, sets: 3, reps: 10, rest: 60,
                                        trainingDay: day, type: .dynamic))
        }
        try ctx.save()
        return day
    }

    // MARK: - Start

    func test_start_placesAllSessionsOnWeekdays() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])

        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), Set(0..<18))
        for (_, dates) in byDate {
            XCTAssertEqual(dates.count, 1)
            XCTAssertTrue([1, 3, 5].contains(weekday(dates.first!)))
        }
        XCTAssertEqual(byDate[0], [date(23)])
        let first = try rows(of: e, session: 0)
        XCTAssertEqual(first.map(\.name),
                       ["Warm-up", "Dead hang", "Scapular pull-ups", "Negative pull-ups", "Australian rows"])
        XCTAssertEqual(first.first?.type, .warmup)
        XCTAssertEqual(e.startDate, date(23))
        XCTAssertEqual(e.weekdays, [1, 3, 5])
        XCTAssertFalse(e.isFinished)
        XCTAssertFalse(e.isPaused)
        XCTAssertEqual(try sut.activeEnrollment(), e)
        XCTAssertEqual(try fetch(TrainingDay.self).count, 18)
    }

    func test_start_onDayWithPlan_appendsAfterUserExercises() throws {
        let day = try addUserDay(date(23), exercises: ["Curls", "Squats"])
        let sut = service()

        let preview = try sut.preview(firstPullUp, weekdays: [1, 3, 5])
        XCTAssertEqual(preview.daysWithPlan, 1)
        XCTAssertEqual(preview.dates.count, 18)
        XCTAssertEqual(preview.dates.first, date(23))
        XCTAssertEqual(preview.endDate, preview.dates.last)
        // A preview places nothing.
        XCTAssertEqual(try fetch(TrainingExercise.self).count, 2)

        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])

        XCTAssertEqual(try days(on: date(23)).count, 1)
        let all = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(all.map(\.name),
                       ["Curls", "Squats", "Dead hang", "Scapular pull-ups", "Negative pull-ups", "Australian rows"])
        XCTAssertEqual(all.map(\.order), [0, 1, 2, 3, 4, 5])
        XCTAssertNil(all[0].programEnrollmentID)
        XCTAssertNil(all[1].programEnrollmentID)
        XCTAssertTrue(all.dropFirst(2).allSatisfy { $0.programEnrollmentID == e.id && $0.programSessionIndex == 0 })
    }

    func test_start_whileActive_stopsPrevious() throws {
        let sut = service()
        let old = try sut.start(pushUpBuilder, weekdays: [1, 3, 5])
        old.createdAt = date(23, hour: 9)

        let new = try sut.start(firstPullUp, weekdays: [1, 3, 5])

        XCTAssertTrue(old.isFinished)
        XCTAssertTrue(try tagged(old).isEmpty)
        XCTAssertFalse(new.isFinished)
        XCTAssertEqual(try sut.activeEnrollment(), new)
        // The day emptied by the stop gets the new program with a warm-up.
        XCTAssertEqual(try rows(of: new, session: 0).first?.name, "Warm-up")
        XCTAssertEqual(try days(on: date(23)).count, 1)
    }

    func test_start_invalidWeekdays_throws() throws {
        let sut = service()
        XCTAssertThrowsError(try sut.start(firstPullUp, weekdays: [0, 8])) { error in
            XCTAssertEqual(error as? ProgramServiceError, .invalidWeekdays)
        }
        XCTAssertTrue(try fetch(ProgramEnrollment.self).isEmpty)
    }

    // MARK: - Pause

    func test_pause_keepsUserExercisesOnSharedDay() throws {
        let shared = try addUserDay(date(25), exercises: ["Curls"])
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        // The user deletes one program row of the shared day by hand.
        let handDeleted = try rows(of: e, session: 1).first!
        XCTAssertEqual(handDeleted.trainingDay, shared)
        ctx.delete(handDeleted)
        try ctx.save()

        try sut.pause(e)

        XCTAssertTrue(e.isPaused)
        XCTAssertTrue(try tagged(e).isEmpty)
        XCTAssertEqual(try days(on: date(25)).count, 1)
        XCTAssertEqual(shared.exercises.map(\.name), ["Curls"])
        XCTAssertTrue(try days(on: date(23)).isEmpty)
        XCTAssertEqual(try fetch(TrainingDay.self).count, 1)
    }

    func test_pause_keepsPastAndStartedSessions() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        try rows(of: e, session: 2)[1].setsDone = 1   // Fri 25, started
        try ctx.save()

        try service().pause(e)

        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), [0, 2])
        XCTAssertEqual(byDate[0], [date(21)])
        XCTAssertEqual(byDate[2], [date(25)])
        XCTAssertEqual(try rows(of: e, session: 0).count, 5)
        XCTAssertEqual(try rows(of: e, session: 2).count, 5)
        XCTAssertTrue(try days(on: date(23)).isEmpty)
    }

    // MARK: - Resume

    func test_resume_placesRemainingFromToday() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: 0...1)
        try sut.pause(e)
        XCTAssertEqual(Set(try sessionDates(e).keys), [0, 1])

        try service(now: date(25, hour: 8)).resume(e)

        XCTAssertFalse(e.isPaused)
        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), Set(0..<18))
        XCTAssertTrue(byDate.values.allSatisfy { $0.count == 1 })
        XCTAssertEqual(byDate[2], [date(25)])
        XCTAssertEqual(byDate[3], [date(28)])
        XCTAssertEqual(try rows(of: e, session: 2).count, 4, "Fri 25 had a plan: no second warm-up")
        // One placement per session, no copies.
        XCTAssertEqual(try rows(of: e, session: 5).count, 5)
    }

    // MARK: - Move days

    func test_moveDays_keepsStartedFutureSession() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        XCTAssertEqual(try sessionDates(e)[3], [date(28)])
        try rows(of: e, session: 3)[2].setsDone = 1
        try ctx.save()

        let sut = service()
        try sut.moveDays(e, to: [2, 4, 6])

        XCTAssertEqual(e.weekdays, [2, 4, 6])
        XCTAssertFalse(e.isPaused)
        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), Set(0..<18))
        XCTAssertTrue(byDate.values.allSatisfy { $0.count == 1 })
        XCTAssertEqual(byDate[0], [date(21)], "past day stays")
        XCTAssertEqual(byDate[3], [date(28)], "started session stays")
        XCTAssertEqual(try rows(of: e, session: 3).count, 5)
        XCTAssertEqual(byDate[1], [date(24)])
        XCTAssertEqual(byDate[2], [date(26)])
        for (index, dates) in byDate where ![0, 3].contains(index) {
            XCTAssertTrue([2, 4, 6].contains(weekday(dates.first!)), "session \(index)")
        }
        XCTAssertTrue(try sut.status(of: e)!.doneSessions.contains(3))
    }

    func test_moveDays_invalidWeekdays_throwsAndKeepsPlan() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        XCTAssertThrowsError(try sut.moveDays(e, to: [])) { error in
            XCTAssertEqual(error as? ProgramServiceError, .invalidWeekdays)
        }
        XCTAssertEqual(e.weekdays, [1, 3, 5])
        XCTAssertEqual(Set(try sessionDates(e).keys), Set(0..<18))
    }

    // MARK: - Stop

    func test_stop_removesFutureUntouchedOnly() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        try rows(of: e, session: 1).first!.setsDone = 1   // today, Wed 23
        try ctx.save()

        let sut = service()
        try sut.stop(e)

        XCTAssertTrue(e.isFinished)
        XCTAssertEqual(Set(try sessionDates(e).keys), [0, 1])
        XCTAssertNil(try sut.activeEnrollment())
        XCTAssertEqual(try fetch(TrainingDay.self).count, 2)
    }

    // MARK: - Status and completion

    func test_status_weekAndWorkoutInWeek() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: 0...3)

        let status = try XCTUnwrap(try sut.status(of: e))

        XCTAssertEqual(status.program, firstPullUp)
        XCTAssertEqual(status.doneSessions, [0, 1, 2, 3])
        XCTAssertEqual(status.nextSession, 4)
        XCTAssertFalse(status.isComplete)
        XCTAssertEqual(status.week, 2)
        XCTAssertEqual(status.workoutInWeek, 2)
        XCTAssertFalse(e.isFinished)
    }

    func test_status_unknownProgram_isNil() throws {
        let e = ProgramEnrollment(programID: "nope", startDate: date(23), weekdays: [1])
        ctx.insert(e)
        try ctx.save()
        XCTAssertNil(try service().status(of: e))
    }

    func test_complete_showsUntilDismissed() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: 0..<18)

        let status = try XCTUnwrap(try sut.status(of: e))

        XCTAssertTrue(status.isComplete)
        XCTAssertNil(status.nextSession)
        XCTAssertEqual(status.week, 6)
        XCTAssertEqual(status.workoutInWeek, 3)
        XCTAssertTrue(e.isFinished)
        XCTAssertFalse(e.isCompletionDismissed)
        XCTAssertEqual(try sut.activeEnrollment(), e)

        try sut.dismissCompletion(e)

        XCTAssertTrue(e.isCompletionDismissed)
        XCTAssertNil(try sut.activeEnrollment())
    }

    func test_start_afterComplete_dismissesInsteadOfStopping() throws {
        let sut = service()
        let done = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(done, sessions: 0..<18)

        let next = try sut.start(pushUpBuilder, weekdays: [1, 3, 5])

        XCTAssertTrue(done.isCompletionDismissed)
        XCTAssertEqual(Set(try sessionDates(done).keys), Set(0..<18), "logged work stays")
        XCTAssertEqual(try sut.activeEnrollment(), next)
    }

    // MARK: - Ready workouts

    func test_addWorkout_toEmptyDay_addsWarmupAndRows_untagged() throws {
        let day = try service().addWorkout(streetClassic, to: date(24, hour: 15))

        XCTAssertEqual(day.date, date(24))
        let rows = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(rows.count, 1 + 5 + 8 + 2)
        XCTAssertEqual(rows.first?.type, .warmup)
        XCTAssertEqual(rows.map(\.order), Array(0..<16))
        XCTAssertTrue(rows.allSatisfy { $0.programEnrollmentID == nil && $0.programSessionIndex == nil })
        XCTAssertEqual(try fetch(TrainingDay.self).count, 1)
    }

    func test_addWorkout_toPlannedDay_appends() throws {
        let existing = try addUserDay(date(24), exercises: ["Curls", "Squats"])

        let day = try service().addWorkout(streetClassic, to: date(24, hour: 18))

        XCTAssertEqual(day, existing)
        let rows = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(rows.count, 2 + 15)
        XCTAssertEqual(rows.map(\.order), Array(0..<17))
        XCTAssertEqual(Array(rows.prefix(3).map(\.name)), ["Curls", "Squats", "Pull-ups"])
        XCTAssertFalse(rows.contains { $0.type == .warmup })
        XCTAssertEqual(try fetch(TrainingDay.self).count, 1)
    }

    func test_saveCopy_createsPresetWithGroups() throws {
        ctx.insert(Preset(name: "Mine", order: 3))
        try ctx.save()

        let preset = try service().saveCopy(of: streetClassic)

        XCTAssertEqual(preset.name, "Street classic")
        XCTAssertEqual(preset.order, 4)
        let rows = preset.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(rows.count, 1 + 5 + 8 + 2)
        XCTAssertEqual(rows.map(\.order), Array(0..<16))
        XCTAssertEqual(rows[0].name, "Warm-up")
        XCTAssertEqual(rows[0].type, .warmup)
        XCTAssertEqual(rows[1...5].map(\.reps), [1, 2, 3, 4, 5])
        let pullGroup = Set(rows[1...5].map(\.ladderGroupID))
        let dipGroup = Set(rows[6...13].map(\.ladderGroupID))
        XCTAssertEqual(pullGroup.count, 1)
        XCTAssertEqual(dipGroup.count, 1)
        XCTAssertNotNil(pullGroup.first!)
        XCTAssertNotNil(dipGroup.first!)
        XCTAssertNotEqual(pullGroup, dipGroup)
        XCTAssertNil(rows[0].ladderGroupID)
        XCTAssertNil(rows[14].ladderGroupID)
        XCTAssertEqual(rows[14].name, "Push-ups")
        XCTAssertEqual(rows[15].name, "Hanging knee raises")
        // A copy makes no training day.
        XCTAssertTrue(try fetch(TrainingDay.self).isEmpty)
        XCTAssertTrue(try fetch(TrainingExercise.self).isEmpty)
        XCTAssertEqual(try fetch(Preset.self).count, 2)
    }
}
