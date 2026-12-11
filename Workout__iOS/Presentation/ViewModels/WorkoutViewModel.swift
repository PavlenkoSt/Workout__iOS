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

    /// Earliest set logged since the workout screen opened, else the time it opened.
    /// Sets logged before that (a morning set from Home) do not stretch the clock.
    func workoutStart(for day: TrainingDay, openedAt: Date) -> Date {
        day.exercises.flatMap(\.setLogs).map(\.loggedAt).filter { $0 >= openedAt }.min() ?? openedAt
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
