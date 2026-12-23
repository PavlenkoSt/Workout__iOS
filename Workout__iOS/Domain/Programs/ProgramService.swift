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
    /// user did not dismiss yet. Never a stopped one (finished and not complete).
    func activeEnrollment() throws -> ProgramEnrollment? {
        try showableEnrollments().first
    }

    /// Nil when the enrollment's program is not in the catalog. When every session is done,
    /// this marks the enrollment finished (and keeps `isCompletionDismissed` false).
    func status(of enrollment: ProgramEnrollment) throws -> ProgramStatus? {
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return nil }
        let rows = try Self.taggedRows(of: enrollment, in: context)
        let done = Self.doneSessions(in: rows)
        let next = (0..<program.sessionCount).first { !done.contains($0) }
        if next == nil, !enrollment.isFinished {
            try perform { enrollment.isFinished = true }
        }
        return ProgramStatus(program: program, enrollment: enrollment, doneSessions: done, nextSession: next)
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
    func pause(_ enrollment: ProgramEnrollment) throws {
        try perform {
            try removeUntouchedPlacements(of: enrollment)
            enrollment.isPaused = true
        }
    }

    /// Places each not-done session that has no placement left, from today on the weekdays.
    func resume(_ enrollment: ProgramEnrollment) throws {
        try perform { try resumeWithoutSave(enrollment) }
    }

    /// Pause, new weekdays, resume, as one save.
    func moveDays(_ enrollment: ProgramEnrollment, to weekdays: Set<Int>) throws {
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

    /// Oldest first (tie: smaller id), the same order as the merge pass.
    private func showableEnrollments() throws -> [ProgramEnrollment] {
        try context.fetch(FetchDescriptor<ProgramEnrollment>())
            .filter { !$0.isDeleted }
            .filter { e in
                if !e.isFinished { return true }
                if e.isCompletionDismissed { return false }
                return try isComplete(e)
            }
            .sorted(by: Self.olderFirst)
    }

    nonisolated static func olderFirst(_ a: ProgramEnrollment, _ b: ProgramEnrollment) -> Bool {
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    /// False when the program is not in the catalog.
    private func isComplete(_ enrollment: ProgramEnrollment) throws -> Bool {
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return false }
        let done = Self.doneSessions(in: try Self.taggedRows(of: enrollment, in: context))
        return (0..<program.sessionCount).allSatisfy(done.contains)
    }

    private func removeUntouchedPlacements(of enrollment: ProgramEnrollment) throws {
        let emptied = try Self.deleteUntouchedPlacements(
            of: enrollment, in: context, calendar: calendar, now: now())
        for day in emptied { context.delete(day) }
    }

    private func resumeWithoutSave(_ enrollment: ProgramEnrollment) throws {
        defer { enrollment.isPaused = false }
        guard let program = ProgramCatalog.program(id: enrollment.programID) else { return }
        let rows = try Self.taggedRows(of: enrollment, in: context)
        let done = Self.doneSessions(in: rows)
        let placed = Set(rows.compactMap(\.programSessionIndex))
        let remaining = (0..<program.sessionCount).filter { !done.contains($0) && !placed.contains($0) }
        try place(remaining, of: program, for: enrollment)
    }

    /// Session `sessions[i]` goes on the i-th chosen weekday from today.
    private func place(_ sessions: [Int], of program: Program, for enrollment: ProgramEnrollment) throws {
        let dates = ProgramScheduler.dates(
            count: sessions.count, weekdays: enrollment.weekdays, from: now(), calendar: calendar)
        for (session, date) in zip(sessions, dates) {
            let (_, rows) = try append(program.exercises(forSession: session), to: date)
            for row in rows {
                row.programEnrollmentID = enrollment.id
                row.programSessionIndex = session
            }
        }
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
