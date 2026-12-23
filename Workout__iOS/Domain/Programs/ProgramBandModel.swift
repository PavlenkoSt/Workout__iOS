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

    /// VoiceOver reads the band as one element: "<title>, <subtitle>".
    var accessibilityLabel: String { "\(title), \(subtitle)" }

    /// Nil without a status: Home shows no band.
    static func make(status: ProgramStatus?) -> ProgramBandModel? {
        guard let status else { return nil }
        let program = status.program
        let count = max(program.sessionCount, 1)
        let progress = min(Double(status.doneSessions.count) / Double(count), 1)
        if status.isComplete {
            return ProgramBandModel(
                title: "Program complete", subtitle: program.name, progress: progress,
                isComplete: true, isPaused: false, week: status.week)
        }
        let isPaused = status.enrollment.isPaused
        return ProgramBandModel(
            title: "\(program.name) · Week \(status.week)",
            subtitle: isPaused
                ? "Paused"
                : "Workout \(status.workoutInWeek) of \(program.daysPerWeek) this week",
            progress: progress, isComplete: false, isPaused: isPaused, week: status.week)
    }
}
