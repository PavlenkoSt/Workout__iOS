//
//  ProgramService.swift
//  Workout__iOS
//

import Combine
import Foundation
import SwiftData

enum ProgramServiceError: Error, Equatable {
    /// No weekday in 1...7 was chosen.
    case invalidWeekdays
}

/// Runs catalog programs on the calendar and adds ready workouts.
///
/// Program work is found only through the tags `TrainingExercise.programEnrollmentID` and
/// `programSessionIndex`, never by name. Past days and rows with logged sets are never deleted
/// or moved. Each public call that changes data saves once; on an error it rolls back.
@MainActor
final class ProgramService: ObservableObject {
    private let context: ModelContext
    private let calendar: Calendar
    private let now: () -> Date

    init(context: ModelContext, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.context = context
        self.calendar = calendar
        self.now = now
    }

    // MARK: - Reading

    /// The enrollment that Today shows: the oldest not-finished one, or a complete one that the
    /// user did not dismiss yet (whether or not `finishIfComplete` ran). Never a stopped one
    /// (finished and paused: `stop` and the merge pass set both).
    func activeEnrollment() throws -> ProgramEnrollment? {
        try showableEnrollments().first
    }

    /// A pure read: saves nothing. Nil when the enrollment's program is not in the catalog.
    /// `nextSession` and completion follow `Progress.nextSession(sessionCount:)`.
    func status(of enrollment: ProgramEnrollment) throws -> ProgramStatus? {
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return nil }
        let progress = try Self.progress(of: enrollment, in: context, calendar: calendar, now: now())
        let next = progress.nextSession(sessionCount: program.sessionCount)
        return ProgramStatus(program: program, enrollment: enrollment,
                             doneSessions: progress.done, nextSession: next)
    }

    /// Marks a complete enrollment finished (one save). Keeps `isCompletionDismissed` false, so
    /// Today shows "Program complete" until `dismissCompletion`. Does nothing otherwise.
    func finishIfComplete(_ enrollment: ProgramEnrollment) throws {
        guard !enrollment.isFinished, try isComplete(enrollment) else { return }
        try perform {
            enrollment.isFinished = true
            enrollment.isPaused = false
        }
    }

    /// The dates `start` would use from today, and how many of them already have a plan.
    /// Places nothing. Weekdays outside 1...7 are ignored; with none left, `dates` is empty.
    func preview(_ program: Program, weekdays: Set<Int>) throws -> ProgramStartPreview {
        let dates = ProgramScheduler.dates(
            count: program.sessionCount, weekdays: weekdays.intersection(1...7),
            from: now(), calendar: calendar)
        let daysWithPlan = try dates.filter { date in
            try days(on: date).contains { !liveExercises(of: $0).isEmpty }
        }.count
        return ProgramStartPreview(dates: dates, daysWithPlan: daysWithPlan)
    }

    /// The dates `moveDays(enrollment, to: weekdays)` would use, by the same rule: the started
    /// sessions on today or later keep their dates, and every not-done session (missed ones
    /// included) goes on the next free chosen weekday from today. `daysWithPlan` counts only
    /// dates with live exercises that are not this enrollment's. Places nothing.
    func movePreview(_ enrollment: ProgramEnrollment, weekdays: Set<Int>) throws -> ProgramStartPreview {
        guard let program = ProgramCatalog.program(id: enrollment.programID) else {
            return ProgramStartPreview(dates: [], daysWithPlan: 0)
        }
        let today = calendar.startOfDay(for: now())
        let rows = try Self.taggedRows(of: enrollment, in: context)
        let done = Self.doneSessions(in: rows)
        let remaining = (0..<program.sessionCount).filter { !done.contains($0) }
        // After `deleteUntouchedPlacements`, only rows of done sessions stay on today or later.
        let occupied = Set(rows.compactMap { row -> Date? in
            guard let session = row.programSessionIndex, done.contains(session),
                  let day = row.trainingDay, !day.isDeleted, day.date >= today else { return nil }
            return calendar.startOfDay(for: day.date)
        })
        let dates = placementDates(count: remaining.count, weekdays: weekdays.intersection(1...7),
                                   skipping: occupied)
        let id = enrollment.id
        let daysWithPlan = try dates.filter { date in
            try days(on: date).contains { day in
                liveExercises(of: day).contains { $0.programEnrollmentID != id }
            }
        }.count
        return ProgramStartPreview(dates: dates, daysWithPlan: daysWithPlan)
    }

    // MARK: - Program actions

    /// Ends the shown enrollment first: a complete one is dismissed, a running one is stopped.
    /// Then places every session from today on `weekdays`.
    @discardableResult
    func start(_ program: Program, weekdays: Set<Int>) throws -> ProgramEnrollment {
        let weekdays = try Self.validated(weekdays)
        return try perform {
            for previous in try showableEnrollments() {
                if try isComplete(previous) {
                    previous.isFinished = true
                    previous.isPaused = false
                    previous.isCompletionDismissed = true
                } else {
                    try removeUntouchedPlacements(of: previous)
                    previous.isPaused = true
                    previous.isFinished = true
                }
            }
            let today = calendar.startOfDay(for: now())
            let enrollment = ProgramEnrollment(
                programID: program.id, startDate: today, weekdays: weekdays, createdAt: now())
            context.insert(enrollment)
            try place(Array(0..<program.sessionCount), of: program, for: enrollment)
            return enrollment
        }
    }

    /// Removes the untouched placements of not-done sessions, and days that this leaves empty.
    /// Does nothing on a finished or complete enrollment.
    func pause(_ enrollment: ProgramEnrollment) throws {
        guard !enrollment.isFinished, try !isComplete(enrollment) else { return }
        try perform {
            try removeUntouchedPlacements(of: enrollment)
            enrollment.isPaused = true
        }
    }

    /// Places each not-done session that has no placement on today or later (missed sessions
    /// included), from today on the weekdays. Past rows stay where they are.
    /// Does nothing on a finished (stopped) or complete enrollment.
    func resume(_ enrollment: ProgramEnrollment) throws {
        guard !enrollment.isFinished, try !isComplete(enrollment) else { return }
        try perform { try resumeWithoutSave(enrollment) }
    }

    /// Pause, new weekdays, resume, as one save. Does nothing on a finished or complete
    /// enrollment (no weekday check either).
    func moveDays(_ enrollment: ProgramEnrollment, to weekdays: Set<Int>) throws {
        guard !enrollment.isFinished, try !isComplete(enrollment) else { return }
        let weekdays = try Self.validated(weekdays)
        try perform {
            try removeUntouchedPlacements(of: enrollment)
            enrollment.weekdays = weekdays
            try resumeWithoutSave(enrollment)
        }
    }

    /// Pause, then finished. Done and past work stays.
    func stop(_ enrollment: ProgramEnrollment) throws {
        try perform {
            try removeUntouchedPlacements(of: enrollment)
            enrollment.isPaused = true
            enrollment.isFinished = true
        }
    }

    /// Hides "Program complete".
    func dismissCompletion(_ enrollment: ProgramEnrollment) throws {
        try perform {
            enrollment.isFinished = true
            enrollment.isPaused = false
            enrollment.isCompletionDismissed = true
        }
    }

    // MARK: - Ready workouts

    /// Adds the workout's rows after the day's exercises (a warm-up first only on an empty day).
    /// The rows are not tagged: they are normal exercises.
    @discardableResult
    func addWorkout(_ workout: PlanWorkout, to date: Date) throws -> TrainingDay {
        try perform {
            let (day, _) = try append(workout.exercises, to: date)
            return day
        }
    }

    /// A My workout (preset) with the workout's rows in expanded order, warm-up included.
    /// Each ladder keeps one group id for its rungs.
    @discardableResult
    func saveCopy(of workout: PlanWorkout) throws -> Preset {
        try perform {
            let highest = try context.fetch(FetchDescriptor<Preset>()).map(\.order).max()
            let preset = Preset(name: workout.name, order: (highest ?? -1) + 1)
            context.insert(preset)
            // A scratch day that is never inserted: its rows stay out of the context and are
            // only read here.
            let scratch = TrainingDay(date: calendar.startOfDay(for: now()))
            let rows = PlanExpander.exercises(
                for: workout.exercises, in: scratch, startingOrder: 0, includeWarmup: true)
            for (index, row) in rows.enumerated() {
                let copy = PresetExercise(
                    name: row.name, order: index, sets: row.sets, reps: row.reps, rest: row.rest,
                    preset: preset, type: row.type)
                copy.ladderGroupID = row.ladderGroupID
                context.insert(copy)
            }
            return preset
        }
    }

    // MARK: - Shared with StoreMerger

    /// Tagged rows of the enrollment that still exist, with or without a day.
    static func taggedRows(of enrollment: ProgramEnrollment, in context: ModelContext) throws -> [TrainingExercise] {
        let id: UUID? = enrollment.id
        let descriptor = FetchDescriptor<TrainingExercise>(
            predicate: #Predicate { $0.programEnrollmentID == id })
        return try context.fetch(descriptor).filter { !$0.isDeleted }
    }

    /// A session is done when any of its rows has a logged set.
    static func doneSessions(in rows: [TrainingExercise]) -> Set<Int> {
        Set(rows.filter { $0.setsDone > 0 }.compactMap(\.programSessionIndex))
    }

    /// Deletes the untouched placements (no logged set, on a day from the start of today) of the
    /// enrollment's not-done sessions. Returns the days that this left without exercises.
    /// Past days, rows with logged sets, the other rows of a done session, rows without a day,
    /// and untagged rows on the same day stay.
    @discardableResult
    static func deleteUntouchedPlacements(
        of enrollment: ProgramEnrollment, in context: ModelContext, calendar: Calendar, now: Date
    ) throws -> [TrainingDay] {
        let today = calendar.startOfDay(for: now)
        let rows = try taggedRows(of: enrollment, in: context)
        let done = doneSessions(in: rows)
        var touchedDays: [PersistentIdentifier: TrainingDay] = [:]
        for row in rows {
            guard let session = row.programSessionIndex, !done.contains(session),
                  row.setsDone == 0, let day = row.trainingDay, day.date >= today
            else { continue }
            touchedDays[day.persistentModelID] = day
            context.delete(row)
        }
        return touchedDays.values.filter { day in
            day.exercises.allSatisfy(\.isDeleted)
        }
    }

    // MARK: - Private

    private static func validated(_ weekdays: Set<Int>) throws -> Set<Int> {
        let valid = weekdays.intersection(1...7)
        guard !valid.isEmpty else { throw ProgramServiceError.invalidWeekdays }
        return valid
    }

    /// Runs `body`, then saves once. On any error, drops every unsaved change.
    private func perform<T>(_ body: () throws -> T) throws -> T {
        do {
            let result = try body()
            try context.save()
            objectWillChange.send()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Oldest first (tie: smaller id). The merge pass keeps the newest running enrollment
    /// (`newerFirst`) and stops the others, so after a merge at most one of these is running.
    private func showableEnrollments() throws -> [ProgramEnrollment] {
        try context.fetch(FetchDescriptor<ProgramEnrollment>())
            .filter { !$0.isDeleted }
            .filter { e in
                if !e.isFinished { return true }
                // Stopped (`stop`, merge) or dismissed: never shown again.
                if e.isPaused || e.isCompletionDismissed { return false }
                return try isComplete(e)
            }
            .sorted(by: Self.olderFirst)
    }

    nonisolated static func olderFirst(_ a: ProgramEnrollment, _ b: ProgramEnrollment) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    /// Newest `createdAt` first (tie: smaller id). The merge pass keeps the first one.
    nonisolated static func newerFirst(_ a: ProgramEnrollment, _ b: ProgramEnrollment) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    private func isComplete(_ enrollment: ProgramEnrollment) throws -> Bool {
        try Self.isComplete(enrollment, in: context, calendar: calendar, now: now())
    }

    /// The one completion rule, for the service and `StoreMerger`: no session is pending
    /// (`Progress.nextSession` is nil). False when the program is not in the catalog.
    static func isComplete(_ enrollment: ProgramEnrollment, in context: ModelContext,
                           calendar: Calendar, now: Date) throws -> Bool {
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return false }
        return try progress(of: enrollment, in: context, calendar: calendar, now: now)
            .nextSession(sessionCount: program.sessionCount) == nil
    }

    /// What the enrollment's live rows say. Rows without a day never count as a placement.
    struct Progress {
        var isPaused = false
        /// Sessions with a logged set (rows without a day included: the set was logged).
        var done: Set<Int> = []
        /// Sessions with a row on any day.
        var placed: Set<Int> = []
        /// Sessions with a row on a day from the start of today.
        var placedFromToday: Set<Int> = []
        /// Start-of-day dates from today that hold a row of this enrollment.
        var occupiedDates: Set<Date> = []

        /// A session is *missed* when it is not done and all its placements are on days before
        /// today. While not paused, a not-done session with no placement at all is missed too
        /// when a later session has a placement (on any date): the user deleted its day.
        /// The next session is the first not-done one placed on today or later; else the first
        /// not-done one that is not missed (not placed, for example after a pause, or while an
        /// iCloud import has not brought the later sessions yet); else nil, which means
        /// complete: every session is done or missed.
        /// While paused, missed sessions still count: complete only when every session is done
        /// (a pause can leave a re-placed missed session with past rows only).
        func nextSession(sessionCount: Int) -> Int? {
            let notDone = (0..<sessionCount).filter { !done.contains($0) }
            let lastPlaced = placed.max()
            let next = notDone.first(where: placedFromToday.contains)
                ?? notDone.first { session in
                    guard !placed.contains(session) else { return false }
                    // A deleted day: a later session is placed.
                    if !isPaused, let lastPlaced, lastPlaced > session { return false }
                    return true
                }
            return isPaused ? next ?? notDone.first : next
        }
    }

    static func progress(of enrollment: ProgramEnrollment, in context: ModelContext,
                         calendar: Calendar, now: Date) throws -> Progress {
        let today = calendar.startOfDay(for: now)
        var result = Progress(isPaused: enrollment.isPaused)
        for row in try taggedRows(of: enrollment, in: context) {
            guard let session = row.programSessionIndex else { continue }
            if row.setsDone > 0 { result.done.insert(session) }
            guard let day = row.trainingDay, !day.isDeleted else { continue }
            result.placed.insert(session)
            if day.date >= today {
                result.placedFromToday.insert(session)
                result.occupiedDates.insert(calendar.startOfDay(for: day.date))
            }
        }
        return result
    }

    private func removeUntouchedPlacements(of enrollment: ProgramEnrollment) throws {
        let emptied = try Self.deleteUntouchedPlacements(
            of: enrollment, in: context, calendar: calendar, now: now())
        for day in emptied { context.delete(day) }
    }

    /// Known and accepted: on a running (not paused) enrollment, the sessions placed here come
    /// after the ones that are already placed, so a missed session can land after later
    /// sessions in calendar order. The UI offers resume only when paused, and `moveDays` first
    /// removes the untouched placements, so it places in session order.
    private func resumeWithoutSave(_ enrollment: ProgramEnrollment) throws {
        defer { enrollment.isPaused = false }
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return }
        let progress = try Self.progress(of: enrollment, in: context, calendar: calendar, now: now())
        let remaining = (0..<program.sessionCount).filter {
            !progress.done.contains($0) && !progress.placedFromToday.contains($0)
        }
        try place(remaining, of: program, for: enrollment, skipping: progress.occupiedDates)
    }

    /// Sessions in order, one on each chosen weekday from today. A date in `occupied` (it holds
    /// a row of this enrollment) is skipped: never two sessions on one day.
    private func place(_ sessions: [Int], of program: Program, for enrollment: ProgramEnrollment,
                       skipping occupied: Set<Date> = []) throws {
        let dates = placementDates(count: sessions.count, weekdays: enrollment.weekdays, skipping: occupied)
        for (session, date) in zip(sessions, dates) {
            let (_, rows) = try append(program.exercises(forSession: session), to: date)
            for row in rows {
                row.programEnrollmentID = enrollment.id
                row.programSessionIndex = session
            }
        }
    }

    /// The first `count` chosen weekdays from today that are not in `occupied`. `place` and
    /// `movePreview` share it, so the sheet shows the dates that a move uses.
    private func placementDates(count: Int, weekdays: Set<Int>, skipping occupied: Set<Date>) -> [Date] {
        // Each occupied date can push the list back by at most one date.
        Array(ProgramScheduler.dates(
            count: count + occupied.count, weekdays: weekdays, from: now(), calendar: calendar)
            .filter { !occupied.contains($0) }
            .prefix(count))
    }

    /// Fetches or creates the date's day and inserts the plan's rows after its highest `order`.
    /// The warm-up is added only when no day of that date had exercises.
    private func append(_ plan: [PlanExercise], to date: Date) throws -> (TrainingDay, [TrainingExercise]) {
        let existing = try days(on: date)
        let day: TrainingDay
        if let shown = TrainingDay.displayDay(among: existing) {
            day = shown
        } else {
            day = TrainingDay(date: calendar.startOfDay(for: date))
            day.createdAt = now()
            context.insert(day)
        }
        let hadExercises = existing.contains { !liveExercises(of: $0).isEmpty }
        let highest = liveExercises(of: day).map(\.order).max()
        let rows = PlanExpander.exercises(
            for: plan, in: day, startingOrder: (highest ?? -1) + 1, includeWarmup: !hadExercises)
        for row in rows { context.insert(row) }
        return (day, rows)
    }

    /// The not-deleted days of the date's calendar day.
    private func days(on date: Date) throws -> [TrainingDay] {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let descriptor = FetchDescriptor<TrainingDay>(
            predicate: #Predicate { $0.date >= start && $0.date < end })
        return try context.fetch(descriptor).filter { !$0.isDeleted }
    }

    private func liveExercises(of day: TrainingDay) -> [TrainingExercise] {
        day.exercises.filter { !$0.isDeleted }
    }
}
