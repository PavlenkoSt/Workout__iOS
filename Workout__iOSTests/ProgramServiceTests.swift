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
        // Fri 25 holds done session 1: one session per day, so session 2 takes the next free day.
        XCTAssertEqual(byDate[1], [date(25)])
        XCTAssertEqual(byDate[2], [date(28)])
        XCTAssertEqual(byDate[3], [date(30)])
        XCTAssertEqual(try rows(of: e, session: 2).count, 5)
        // One placement per session, no copies.
        XCTAssertEqual(try rows(of: e, session: 5).count, 5)
    }

    // MARK: - Move days

    func test_moveDays_keepsStartedFutureSession() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        XCTAssertEqual(try sessionDates(e)[3], [date(28)])
        try rows(of: e, session: 0)[1].setsDone = 1   // Mon 21, done (not missed)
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

    /// The Move days sheet shows the dates that `moveDays` then uses: a started future session
    /// keeps its date, a missed one is placed again, and only the user's own days count as a plan.
    func test_movePreview_matchesMoveDays() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        try rows(of: e, session: 3)[2].setsDone = 1   // Mon 28, started
        try addUserDay(date(24), exercises: ["Dips"])  // Thu 24
        try ctx.save()
        // Now Wed 23: session 0 (Mon 21) is missed.

        let sut = service()
        let preview = try sut.movePreview(e, weekdays: [2, 4, 6])
        XCTAssertEqual(preview.dates.count, 17)
        XCTAssertFalse(preview.dates.contains(date(28)), "the started session's date is taken")
        XCTAssertEqual(preview.daysWithPlan, 1, "only Thu 24 has the user's own plan")

        try sut.moveDays(e, to: [2, 4, 6])
        let byDate = try sessionDates(e)
        let placed = (0..<18).filter { $0 != 3 }.compactMap { session in
            byDate[session]?.first { $0 >= date(23) }
        }
        XCTAssertEqual(placed.sorted(), preview.dates)
    }

    func test_movePreview_ownProgramDaysAreNotAPlan() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        let preview = try sut.movePreview(e, weekdays: [1, 3, 5])
        XCTAssertEqual(preview.dates.count, 18)
        XCTAssertEqual(preview.daysWithPlan, 0)
        XCTAssertEqual(try sut.movePreview(e, weekdays: []).dates, [])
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
        // `status` is a pure read.
        XCTAssertFalse(e.isFinished)
        XCTAssertFalse(ctx.hasChanges)
        XCTAssertEqual(try sut.activeEnrollment(), e, "shown before finishIfComplete")

        try sut.finishIfComplete(e)

        XCTAssertTrue(e.isFinished)
        XCTAssertFalse(e.isCompletionDismissed)
        XCTAssertFalse(ctx.hasChanges)
        XCTAssertEqual(try sut.activeEnrollment(), e, "shown after finishIfComplete")

        try sut.dismissCompletion(e)

        XCTAssertTrue(e.isCompletionDismissed)
        XCTAssertNil(try sut.activeEnrollment())
    }

    func test_finishIfComplete_notComplete_doesNothing() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try sut.finishIfComplete(e)
        XCTAssertFalse(e.isFinished)
    }

    // MARK: - Missed sessions

    func test_skippedWorkout_nextSessionMovesOn() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: [0])
        // Fri 25 (session 1) is skipped. Mon 28 holds session 2.

        let status = try XCTUnwrap(try service(now: date(28, hour: 10)).status(of: e))

        XCTAssertEqual(status.nextSession, 2)
        XCTAssertEqual(status.week, 1)
        XCTAssertEqual(status.workoutInWeek, 3)
        XCTAssertFalse(status.isComplete)
        XCTAssertEqual(status.doneSessions, [0])
    }

    func test_skippedWorkout_moveDays_replacesMissed() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: [0])
        let sut = service(now: date(28, hour: 8))

        try sut.moveDays(e, to: [2, 4, 6])

        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), Set(0..<18))
        XCTAssertEqual(byDate[0], [date(23)])
        // The missed session keeps its past row and is placed again first, in session order.
        XCTAssertEqual(byDate[1], [date(25), date(29)])
        XCTAssertEqual(byDate[2], [date(31)])
        XCTAssertEqual(byDate[3], [date(2, month: 1, year: 2027)])
        XCTAssertEqual(try sut.status(of: e)?.nextSession, 1)
    }

    func test_skippedWorkouts_stillComplete() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: (0..<18).filter { $0 != 1 })   // Fri 25 skipped
        let later = service(now: date(15, month: 2, year: 2027, hour: 10))

        let status = try XCTUnwrap(try later.status(of: e))

        XCTAssertTrue(status.isComplete)
        XCTAssertFalse(status.doneSessions.contains(1))
        XCTAssertEqual(try later.activeEnrollment(), e)
        try later.finishIfComplete(e)
        XCTAssertTrue(e.isFinished)
        XCTAssertEqual(try later.activeEnrollment(), e)
        // While Fri 25 is still ahead, the same plan is not complete.
        XCTAssertEqual(try sut.status(of: e)?.nextSession, 1)
    }

    func test_paused_withUnplaced_isNotComplete() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: [0])
        try sut.pause(e)

        let later = service(now: date(15, month: 2, year: 2027, hour: 10))
        let status = try XCTUnwrap(try later.status(of: e))

        XCTAssertFalse(status.isComplete)
        XCTAssertEqual(status.nextSession, 1)
        try later.finishIfComplete(e)
        XCTAssertFalse(e.isFinished)
        XCTAssertEqual(try later.activeEnrollment(), e)
    }

    func test_orphanRow_isNotAPlacement() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: [0])
        // Session 1's day was deleted elsewhere; its rows lost their day.
        let fri25 = try XCTUnwrap(try days(on: date(25)).first)
        for row in try rows(of: e, session: 1) { row.trainingDay = nil }
        ctx.delete(fri25)
        try ctx.save()

        try sut.moveDays(e, to: [1, 3, 5])

        XCTAssertEqual(try sessionDates(e)[1], [date(25)], "placed again on a new Fri 25")
        XCTAssertEqual(try sut.status(of: e)?.nextSession, 1)
    }

    func test_paused_withOnlyMissedLeft_isNotComplete() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        // Fri 25 (session 1) skipped; session 17 still ahead, so the program is not complete.
        try markDone(e, sessions: (0..<17).filter { $0 != 1 })
        let mon28 = service(now: date(28, hour: 10))
        try mon28.moveDays(e, to: [1, 3, 5])
        XCTAssertEqual(try sessionDates(e)[1]?.count, 2, "missed session placed again")
        try markDone(e, sessions: [17])

        // The pause removes the new placement: session 1 is left with its past row only.
        try mon28.pause(e)

        XCTAssertTrue(e.isPaused)
        XCTAssertEqual(try sessionDates(e)[1], [date(25)], "only the past row is left")
        let status = try XCTUnwrap(try mon28.status(of: e))
        XCTAssertFalse(status.isComplete)
        XCTAssertEqual(status.nextSession, 1)
        try mon28.finishIfComplete(e)
        XCTAssertFalse(e.isFinished)
    }

    // MARK: - Deleted program days

    /// The user deletes a day the way `TrainingRepository.deleteTrainingDay` does: its
    /// exercises go, then the day.
    private func deleteDay(of e: ProgramEnrollment, session: Int) throws {
        let day = try XCTUnwrap(try rows(of: e, session: session).first?.trainingDay)
        for row in day.exercises { ctx.delete(row) }
        ctx.delete(day)
        try ctx.save()
    }

    func test_deletedSessionDay_laterSessionsDone_isComplete() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try deleteDay(of: e, session: 5)
        try markDone(e, sessions: (0..<18).filter { $0 != 5 })
        let later = service(now: date(15, month: 2, year: 2027, hour: 10))

        let status = try XCTUnwrap(try later.status(of: e))

        XCTAssertTrue(status.isComplete)
        try later.finishIfComplete(e)
        XCTAssertTrue(e.isFinished)
    }

    func test_deletedSessionDay_nextSessionSkipsIt() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try deleteDay(of: e, session: 5)
        try markDone(e, sessions: 0..<5)

        // Mon 4 Jan held session 5. The next placed session is 6 (Wed 6 Jan).
        XCTAssertEqual(try service(now: date(4, month: 1, year: 2027, hour: 10)).status(of: e)?.nextSession, 6)
        // Later sessions missed, the last one still ahead: session 5 is not next.
        try markDone(e, sessions: 6..<17)
        let lastWeek = service(now: date(25, month: 1, year: 2027, hour: 10))
        XCTAssertEqual(try lastWeek.status(of: e)?.nextSession, 17)
    }

    /// A partial iCloud import: the later sessions have not arrived yet, so an unplaced session
    /// with no later placement is still next, never missed.
    func test_unplacedSessions_withoutLaterPlacement_stayNext() throws {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: 0..<5)
        for session in 5..<18 {
            for row in try rows(of: e, session: session) { ctx.delete(row) }
        }
        try ctx.save()
        let later = service(now: date(15, month: 2, year: 2027, hour: 10))

        let status = try XCTUnwrap(try later.status(of: e))

        XCTAssertEqual(status.nextSession, 5)
        XCTAssertFalse(status.isComplete)
    }

    // MARK: - Actions on a finished enrollment

    func test_resume_onStopped_doesNothing() throws {
        let sut = service()
        let e = try sut.start(firstPullUp, weekdays: [1, 3, 5])
        try sut.stop(e)
        let rowCount = try fetch(TrainingExercise.self).count

        try sut.resume(e)
        try sut.moveDays(e, to: [2, 4])
        try sut.pause(e)

        XCTAssertFalse(ctx.hasChanges)
        XCTAssertTrue(e.isPaused)
        XCTAssertTrue(e.isFinished)
        XCTAssertEqual(e.weekdays, [1, 3, 5])
        XCTAssertEqual(try fetch(TrainingExercise.self).count, rowCount)
        XCTAssertNil(try sut.activeEnrollment())
    }

    // MARK: - Actions on a complete enrollment

    /// Complete with one missed session (Fri 25), read on 15 Feb 2027 by `later`: a resume or
    /// move would place the missed session again and hide the "Program complete" band.
    private func completeEnrollment() throws -> (ProgramEnrollment, later: ProgramService) {
        let e = try service().start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: (0..<18).filter { $0 != 1 })
        let later = service(now: date(15, month: 2, year: 2027, hour: 10))
        try later.finishIfComplete(e)
        XCTAssertTrue(e.isFinished)
        return (e, later)
    }

    func test_resume_onComplete_doesNothing() throws {
        let (e, sut) = try completeEnrollment()
        let rowCount = try fetch(TrainingExercise.self).count

        try sut.resume(e)

        XCTAssertFalse(ctx.hasChanges)
        XCTAssertTrue(e.isFinished)
        XCTAssertFalse(e.isPaused)
        XCTAssertEqual(try fetch(TrainingExercise.self).count, rowCount)
        XCTAssertEqual(try sut.activeEnrollment(), e)
    }

    func test_moveDays_onComplete_doesNothing() throws {
        let (e, sut) = try completeEnrollment()
        let rowCount = try fetch(TrainingExercise.self).count

        try sut.moveDays(e, to: [2, 4, 6])

        XCTAssertFalse(ctx.hasChanges)
        XCTAssertEqual(e.weekdays, [1, 3, 5])
        XCTAssertFalse(e.isPaused)
        XCTAssertEqual(try fetch(TrainingExercise.self).count, rowCount)
        XCTAssertEqual(try sut.activeEnrollment(), e)
    }

    func test_pause_onComplete_doesNothing() throws {
        let (e, sut) = try completeEnrollment()

        try sut.pause(e)

        XCTAssertFalse(ctx.hasChanges)
        XCTAssertFalse(e.isPaused)
        XCTAssertEqual(try sut.activeEnrollment(), e)
    }

    // MARK: - One session per day

    func test_moveDays_neverStacksTwoSessionsOnADay() throws {
        let e = try service(now: date(21, hour: 10)).start(firstPullUp, weekdays: [1, 3, 5])
        try markDone(e, sessions: [0, 2])   // Mon 21 done; Fri 25 started ahead of time

        let sut = service()
        try sut.moveDays(e, to: [3, 5])

        let byDate = try sessionDates(e)
        XCTAssertEqual(Set(byDate.keys), Set(0..<18))
        XCTAssertTrue(byDate.values.allSatisfy { $0.count == 1 })
        var sessionsPerDate: [Date: Int] = [:]
        for dates in byDate.values { sessionsPerDate[dates.first!, default: 0] += 1 }
        XCTAssertTrue(sessionsPerDate.values.allSatisfy { $0 == 1 }, "\(sessionsPerDate)")
        XCTAssertEqual(byDate[1], [date(23)])
        XCTAssertEqual(byDate[2], [date(25)])
        XCTAssertEqual(byDate[3], [date(30)])
        XCTAssertEqual(byDate[4], [date(1, month: 1, year: 2027)])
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
