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

    /// The latest new best set or hold; the workout banner reads it, then clears it.
    @Published private(set) var lastRecord: RecordEvent?

    /// Set by the owner of the monetization state; free users stop at `recordLimit` records.
    var isPro = false
    let recordLimit: Int

    private let repository: TrainingRepository
    private let recordsRepository: RecordsRepository

    init(repository: TrainingRepository, restTimer: RestTimer,
         recordsRepository: RecordsRepository? = nil,
         recordLimit: Int = MonetizationConfig.freeRecordLimit) {
        self.repository = repository
        self.restTimer = restTimer
        self.recordsRepository = recordsRepository ?? RecordsRepository(context: repository.context)
        self.recordLimit = recordLimit
    }

    func clearRecordEvent() {
        lastRecord = nil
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
        // Read history before logging, so it cannot contain the new set.
        let unit = Self.recordUnit(for: card.kind)
        let earlier = unit.flatMap { earlierValues(name: step.exercise.name, unit: $0) }
        do {
            if try repository.logSet(for: step.exercise, value: value),
               let unit, let earlier {
                detectRecord(value: value, name: step.exercise.name, unit: unit, earlierValues: earlier)
            }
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

    private static func recordUnit(for kind: WorkoutCardKind) -> RecordUnit? {
        switch kind {
        case .reps: return .reps
        case .seconds: return .sec
        case .session: return nil
        }
    }

    /// Values of all logged sets with this exercise name and unit; nil when the fetch fails,
    /// so that an unknown history never counts as a beaten one.
    private func earlierValues(name: String, unit: RecordUnit) -> [Int]? {
        let key = RecordDetector.normalized(name)
        do {
            return try repository.allSetLogs().compactMap { log in
                guard let exercise = log.exercise,
                      Self.recordUnit(for: WorkoutCard.kind(for: exercise.type)) == unit,
                      RecordDetector.normalized(exercise.name) == key else { return nil }
                return log.value
            }
        } catch {
            print("Failed to fetch set history: \(error)")
            return nil
        }
    }

    private func detectRecord(value: Int, name: String, unit: RecordUnit, earlierValues: [Int]) {
        let record = recordsRepository.getRecordByExercise(name, unit: unit)
        let outcome = RecordDetector.check(value: value, earlierValues: earlierValues,
                                           storedRecord: record?.count)
        guard case .newRecord = outcome else { return }
        do {
            var saved = true
            if let record {
                record.count = value
                record.date = Date()
                record.isAutomatic = true
                try recordsRepository.context.save()
            } else if try isPro || recordsRepository.recordCount() < recordLimit {
                try recordsRepository.insertRecord(
                    RecordModel(exercise: name, count: value, unit: unit, date: Date(), isAutomatic: true))
            } else {
                saved = false
            }
            lastRecord = RecordEvent(exercise: name, value: value, unit: unit, saved: saved)
        } catch {
            print("Failed to save record: \(error)")
        }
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
