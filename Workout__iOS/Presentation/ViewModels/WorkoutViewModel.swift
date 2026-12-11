import Foundation
import Combine

enum LogOutcome: Equatable {
    case logged(cardCompleted: Bool)
    case nothingToLog
}

@MainActor
final class WorkoutViewModel: ObservableObject {
    let restTimer: RestTimer
    @Published var valueOverride: Int?

    private let repository: TrainingRepository

    init(repository: TrainingRepository, restTimer: RestTimer) {
        self.repository = repository
        self.restTimer = restTimer
    }

    @discardableResult
    func logNextSet(in card: WorkoutCard, isLastCard: Bool) -> LogOutcome {
        guard let step = card.currentStep else { return .nothingToLog }
        let value = valueOverride ?? step.target
        // Read rest before logging: restSeconds follows the current step.
        let rest = card.restSeconds
        do {
            try repository.logSet(for: step.exercise, value: value)
        } catch {
            print("Failed to log set: \(error)")
            return .nothingToLog
        }
        valueOverride = nil
        let completed = card.isComplete
        if isLastCard && completed {
            // The workout is over: a rest from the previous set must not keep running.
            restTimer.stop()
        } else if card.kind != .session {
            restTimer.start(seconds: rest, exerciseName: card.title)
        }
        return .logged(cardCompleted: completed)
    }

    /// Earliest logged set of the day, else the time the workout screen opened.
    func workoutStart(for day: TrainingDay, openedAt: Date) -> Date {
        day.exercises.flatMap(\.setLogs).map(\.loggedAt).min() ?? openedAt
    }

    func undoLastSet(in card: WorkoutCard) {
        guard let exercise = card.exercises.last(where: { $0.setsDone > 0 }) else { return }
        do {
            try repository.undoLastSet(for: exercise)
        } catch {
            print("Failed to undo set: \(error)")
        }
        restTimer.stop()
    }
}
