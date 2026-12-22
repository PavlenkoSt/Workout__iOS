import Foundation
import Combine
import SwiftData

enum LogOutcome: Equatable {
    case logged(cardCompleted: Bool)
    case nothingToLog
}

@MainActor
final class WorkoutViewModel: ObservableObject {
    let restTimer: RestTimer

    private let repository: TrainingRepository

    init(repository: TrainingRepository, restTimer: RestTimer) {
        self.repository = repository
        self.restTimer = restTimer
    }

    @discardableResult
    func logNextSet(in card: WorkoutCard, isLastCard: Bool) -> LogOutcome {
        guard let step = card.currentStep else { return .nothingToLog }
        return log(value: step.target, for: step, in: card, isLastCard: isLastCard)
    }

    /// Logs the seconds actually held, which may be under or over the planned target.
    @discardableResult
    func logHold(in card: WorkoutCard, seconds: Int, isLastCard: Bool) -> LogOutcome {
        guard card.kind == .seconds, seconds > 0, let step = card.currentStep else { return .nothingToLog }
        return log(value: seconds, for: step, in: card, isLastCard: isLastCard)
    }

    private func log(value: Int, for step: WorkoutStep, in card: WorkoutCard,
                     isLastCard: Bool) -> LogOutcome {
        // Read rest before logging: restSeconds follows the current step.
        let rest = card.restSeconds
        do {
            try repository.logSet(for: step.exercise, value: value)
        } catch {
            print("Failed to log set: \(error)")
            return .nothingToLog
        }
        let completed = card.isComplete
        if isLastCard && completed {
            // The workout is over: a rest from the previous set must not keep running.
            restTimer.stop()
        } else if card.kind != .session {
            restTimer.start(seconds: rest, exerciseName: card.title)
        }
        return .logged(cardCompleted: completed)
    }

    /// How far before the screen opened a logged set still counts as part of this workout.
    static let workoutStartWindow: TimeInterval = 3 * 3600

    /// Start of the workout clock: the earliest set logged in the 3 hours before the screen
    /// opened, else the time it opened. Reopening mid-workout keeps the clock; a morning set
    /// hours earlier is ignored; a set logged after opening never moves the start.
    func workoutStart(for day: TrainingDay, openedAt: Date) -> Date {
        let windowStart = openedAt.addingTimeInterval(-Self.workoutStartWindow)
        let earliest = day.exercises.flatMap(\.setLogs).map(\.loggedAt)
            .filter { $0 >= windowStart }.min()
        return min(earliest ?? openedAt, openedAt)
    }

    /// "Last time" / "Best" for every card, from the newest `dayLimit` training days before `date`.
    /// Builds the past cards once; call it once per screen appearance, not from `body`.
    func histories(for cards: [WorkoutCard], before date: Date,
                   dayLimit: Int = 90) -> [PersistentIdentifier: ExerciseHistory] {
        let days: [TrainingDay]
        do {
            days = try repository.trainingDays(before: date, limit: dayLimit)
        } catch {
            print("Failed to fetch history: \(error)")
            return [:]
        }
        let pastCards = days.map { WorkoutCard.makeCards(from: $0.exercises) }
        var result: [PersistentIdentifier: ExerciseHistory] = [:]
        for card in cards {
            result[card.id] = ExerciseHistory.make(for: card, pastCards: pastCards)
        }
        return result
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
