//
//  ProgramBandModel.swift
//  Workout__iOS
//

import Foundation

/// The text and progress of the program band on Today. Every value comes from `ProgramStatus`.
struct ProgramBandModel: Equatable {
    /// "<name> · Week <w>", or "Program complete".
    let title: String
    /// "Workout <k> of <n> this week", "Paused", or the program name when complete.
    let subtitle: String
    /// Done sessions over all sessions, 0...1.
    let progress: Double
    let isComplete: Bool
    /// False when complete, also if the enrollment is still marked paused.
    let isPaused: Bool
    /// The catalog week in the badge (the last week when complete).
    let week: Int
    /// Sessions with a logged set, and all sessions of the program.
    let doneCount: Int
    let sessionCount: Int

    /// VoiceOver reads the band as one element: "<title>, <subtitle>".
    var accessibilityLabel: String { "\(title), \(subtitle)" }

    /// VoiceOver reads the progress bar as "<done> of <total> workouts done".
    var accessibilityValue: String { "\(doneCount) of \(sessionCount) workouts done" }

    /// Nil without a status: Home shows no band.
    /// `selectedSession` is the session of this enrollment on the selected day, if that day has
    /// program work (spec decision 9); the band then describes it. Else it describes the next
    /// session. "Paused" and "Program complete" still win.
    static func make(status: ProgramStatus?, selectedSession: Int? = nil) -> ProgramBandModel? {
        guard let status else { return nil }
        let program = status.program
        let session = selectedSession.flatMap { (0..<program.sessionCount).contains($0) ? $0 : nil }
        let week = session.map { program.week(ofSession: $0) } ?? status.week
        let workoutInWeek = session.map { $0 % max(program.daysPerWeek, 1) + 1 } ?? status.workoutInWeek
        let count = max(program.sessionCount, 1)
        let progress = min(Double(status.doneSessions.count) / Double(count), 1)
        if status.isComplete {
            return ProgramBandModel(
                title: "Program complete", subtitle: program.name, progress: progress,
                isComplete: true, isPaused: false, week: status.week,
                doneCount: status.doneSessions.count, sessionCount: program.sessionCount)
        }
        let isPaused = status.enrollment.isPaused
        return ProgramBandModel(
            title: "\(program.name) · Week \(week)",
            subtitle: isPaused
                ? "Paused"
                : "Workout \(workoutInWeek) of \(program.daysPerWeek) this week",
            progress: progress, isComplete: false, isPaused: isPaused, week: week,
            doneCount: status.doneSessions.count, sessionCount: program.sessionCount)
    }
}
