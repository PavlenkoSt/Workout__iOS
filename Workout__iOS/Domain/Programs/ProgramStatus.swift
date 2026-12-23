//
//  ProgramStatus.swift
//  Workout__iOS
//

import Foundation

/// Where an enrollment stands: which sessions are done and which one is next.
struct ProgramStatus: Equatable {
    let program: Program
    let enrollment: ProgramEnrollment
    /// 0-based sessions with at least one logged set.
    let doneSessions: Set<Int>
    /// The session to do next (see `ProgramService.Progress.nextSession`): the first not-done
    /// session placed on today or later; else the first not-done session that is not missed
    /// (missed = all its placements are before today, or, while not paused, no placement while
    /// a later session has one); else nil. While paused, a missed session also counts, so it
    /// is nil only when every session is done.
    let nextSession: Int?

    /// No session is pending: every session is done or missed (or, while paused, done).
    /// A user who skipped some workouts still reaches "Program complete".
    var isComplete: Bool { nextSession == nil }

    /// The session that `week` and `workoutInWeek` describe: the next one, or the last one
    /// when the program is complete.
    var shownSession: Int { nextSession ?? max(program.sessionCount - 1, 0) }

    /// 1-based catalog week of `shownSession`.
    var week: Int { program.week(ofSession: shownSession) }

    /// 1-based position of `shownSession` in its week.
    var workoutInWeek: Int { shownSession % max(program.daysPerWeek, 1) + 1 }
}

/// The dates a start would use, before anything is placed.
struct ProgramStartPreview: Equatable {
    let dates: [Date]
    /// How many of `dates` already have a training day with exercises.
    let daysWithPlan: Int

    var endDate: Date? { dates.last }
}
