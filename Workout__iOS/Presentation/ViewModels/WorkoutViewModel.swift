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

    private struct HistoryKey: Hashable {
        let name: String
        let unit: RecordUnit
    }

    /// What record detection needs from the logged sets of one exercise name and unit.
    private struct History {
        var best: Int?
        var firstDay: Date?

        mutating func add(_ value: Int, on day: Date) {
            best = max(best ?? value, value)
            firstDay = min(firstDay ?? day, day)
        }
    }

    /// One automatic write to the records, so that undoing its set can take it back.
    private struct RecordWrite {
        struct Fields {
            let count: Int
            let date: Date
            let isAutomatic: Bool
        }

        let recordID: PersistentIdentifier
        let written: Int
        /// nil when the write created the record.
        let previous: Fields?
    }

    /// Filled on the first set of a key, dropped on undo and when a workout screen opens.
    private var historyCache: [HistoryKey: History] = [:]
    /// Keyed by the set that caused the write: undoing set after set walks the record back.
    private var recordWrites: [PersistentIdentifier: RecordWrite] = [:]
    /// The set that raised `lastRecord`.
    private var lastRecordSetID: PersistentIdentifier?

    private let repository: TrainingRepository
    private let recordsRepository: RecordsRepository
    private let restActivity: RestActivityControlling
    private var restStopObserver: AnyCancellable?

    init(repository: TrainingRepository, restTimer: RestTimer,
         recordsRepository: RecordsRepository? = nil,
         recordLimit: Int = MonetizationConfig.freeRecordLimit,
         restActivity: RestActivityControlling = NoRestActivity()) {
        self.repository = repository
        self.restTimer = restTimer
        self.recordsRepository = recordsRepository ?? RecordsRepository(context: repository.context)
        self.recordLimit = recordLimit
        self.restActivity = restActivity
        // Every stop of the rest (Stop on the ring, undo, workout finish) ends the activity.
        restStopObserver = restTimer.$endsAt
            .dropFirst()
            .removeDuplicates()
            .filter { $0 == nil }
            .sink { _ in restActivity.end() }
    }

    /// The workout screen of `day` opened: a rest that is over, or that a set of another day
    /// started, is dropped, so the page does not open on "Rest" or "Go". A rest of this day that
    /// still runs stays (its Lock Screen countdown comes back through `resumeRestActivity`).
    func dropStaleRest(for day: TrainingDay, now: Date = Date()) {
        guard restTimer.endsAt != nil else { return }
        let isSameDay = restTimer.dayKey == DayKey.string(for: day.date)
        if !restTimer.isRunning(at: now) || !isSameDay {
            restTimer.stop()
        }
    }

    /// The workout screen closed: the rest activity must not stay on the Lock Screen.
    func endRestActivity() {
        restActivity.end()
    }

    /// The workout screen opened again: a rest that still runs gets its Lock Screen countdown back,
    /// with the next step of `card`.
    func resumeRestActivity(card: WorkoutCard, nextCard: WorkoutCard?, station: StationColor, now: Date = Date()) {
        guard restTimer.isRunning(at: now), let endsAt = restTimer.endsAt else { return }
        restActivity.show(exercise: card.title, endsAt: endsAt,
                          nextLabel: RestActivityController.nextLabel(after: card, nextCard: nextCard),
                          stationHex: station.hex)
    }

    func clearRecordEvent() {
        lastRecord = nil
    }

    @discardableResult
    func logNextSet(in card: WorkoutCard, isLastCard: Bool, nextCard: WorkoutCard? = nil,
                    station: StationColor = .lime) -> LogOutcome {
        guard let step = card.currentStep else { return .nothingToLog }
        return log(value: step.target, for: step, in: card, isLastCard: isLastCard,
                   nextCard: nextCard, station: station)
    }

    /// Logs the seconds actually held, which may be under or over the planned target.
    @discardableResult
    func logHold(in card: WorkoutCard, seconds: Int, isLastCard: Bool, nextCard: WorkoutCard? = nil,
                 station: StationColor = .lime) -> LogOutcome {
        guard card.kind == .seconds, seconds > 0, let step = card.currentStep else { return .nothingToLog }
        return log(value: seconds, for: step, in: card, isLastCard: isLastCard,
                   nextCard: nextCard, station: station)
    }

    private func log(value: Int, for step: WorkoutStep, in card: WorkoutCard,
                     isLastCard: Bool, nextCard: WorkoutCard?, station: StationColor) -> LogOutcome {
        // Read rest before logging: restSeconds follows the current step.
        let rest = card.restSeconds
        // An exercise without a day (an orphan from sync) is never logged.
        guard step.exercise.trainingDay != nil else { return .nothingToLog }
        do {
            try logSet(value: value, for: step.exercise, kind: card.kind, at: Date())
        } catch {
            print("Failed to log set: \(error)")
            return .nothingToLog
        }
        let completed = card.isComplete
        if isLastCard && completed {
            // The workout is over: a rest from the previous set must not keep running.
            restTimer.stop()
        } else if card.kind != .session {
            restTimer.start(seconds: rest, exerciseName: card.title,
                            dayKey: step.exercise.trainingDay.map { DayKey.string(for: $0.date) })
            if let endsAt = restTimer.endsAt {
                restActivity.show(exercise: card.title, endsAt: endsAt,
                                  nextLabel: RestActivityController.nextLabel(after: card, nextCard: nextCard),
                                  stationHex: station.hex)
            }
        }
        return .logged(cardCompleted: completed)
    }

    /// Logs a set done on the watch at `date`, with record detection. The rest runs on the wrist,
    /// so the phone rest timer and its Live Activity stay as they are. False when nothing was logged.
    /// A record it makes takes `date` too. Throws when the store fails, so the watch event can be retried.
    @discardableResult
    func logFromWatch(exercise: TrainingExercise, value: Int, at date: Date) throws -> Bool {
        try logSet(value: value, for: exercise, kind: WorkoutCard.kind(for: exercise.type), at: date)
    }

    /// Undoes the last set of `exercise` from the watch, with its record. The rest timer stays.
    /// Throws when the store fails, so the watch event can be retried.
    @discardableResult
    func undoFromWatch(exercise: TrainingExercise) throws -> Bool {
        try undoLastSetOrThrow(of: exercise, kind: WorkoutCard.kind(for: exercise.type))
    }

    /// Writes the set and runs record detection. False when nothing was logged.
    @discardableResult
    private func logSet(value: Int, for exercise: TrainingExercise, kind: WorkoutCardKind,
                        at date: Date) throws -> Bool {
        // An exercise without a day (an orphan from sync) is never logged.
        guard let trainingDay = exercise.trainingDay else { return false }
        // Read history before logging, so it cannot contain the new set.
        let key = Self.recordUnit(for: kind).map {
            HistoryKey(name: RecordDetector.normalized(exercise.name), unit: $0)
        }
        let history = key.flatMap { self.history(for: $0) }
        guard try repository.logSet(for: exercise, value: value, at: date) else { return false }
        if let key, var history,
           let set = exercise.setLogs.max(by: { $0.index < $1.index }) {
            let day = trainingDay.date.startOfDay
            detectRecord(value: value, name: exercise.name, unit: key.unit,
                         history: history, day: day, setID: set.persistentModelID, date: date)
            history.add(value, on: day)
            historyCache[key] = history
        }
        return true
    }

    private static func recordUnit(for kind: WorkoutCardKind) -> RecordUnit? {
        switch kind {
        case .reps: return .reps
        case .seconds: return .sec
        case .session: return nil
        }
    }

    /// Logged values of every exercise with this name and unit, sets from before set logging
    /// counted once at planned reps (as `ExerciseHistory` does). nil when the fetch fails,
    /// so that an unknown history never counts as a beaten one.
    private func history(for key: HistoryKey) -> History? {
        if let cached = historyCache[key] { return cached }
        do {
            var history = History()
            for exercise in try repository.allExercises()
            where Self.recordUnit(for: WorkoutCard.kind(for: exercise.type)) == key.unit
                && RecordDetector.normalized(exercise.name) == key.name {
                // An exercise without a day (an orphan from sync) is never counted.
                guard let trainingDay = exercise.trainingDay else { continue }
                var values = exercise.setLogs.map(\.value)
                if exercise.setsDone > exercise.setLogs.count { values.append(exercise.reps) }
                let day = trainingDay.date.startOfDay
                values.forEach { history.add($0, on: day) }
            }
            historyCache[key] = history
            return history
        } catch {
            print("Failed to fetch set history: \(error)")
            return nil
        }
    }

    /// `date` is when the set was done: now on the phone, the event time for the watch.
    private func detectRecord(value: Int, name: String, unit: RecordUnit, history: History,
                              day: Date, setID: PersistentIdentifier, date: Date) {
        let record = recordsRepository.getRecordByExercise(name, unit: unit)
        let outcome = RecordDetector.check(
            value: value,
            earlierValues: history.best.map { [$0] } ?? [],
            hasPriorDayHistory: history.firstDay.map { $0 < day } ?? false,
            storedRecord: record?.count)
        guard case .newRecord = outcome else { return }
        do {
            var saved = true
            if let record {
                let previous = RecordWrite.Fields(count: record.count, date: record.date,
                                                  isAutomatic: record.isAutomatic)
                record.count = value
                record.date = date
                record.isAutomatic = true
                try recordsRepository.context.save()
                recordWrites[setID] = RecordWrite(recordID: record.persistentModelID,
                                                       written: value, previous: previous)
            } else if try isPro || recordsRepository.recordCount() < recordLimit {
                let created = RecordModel(exercise: name, count: value, unit: unit, date: date,
                                          isAutomatic: true)
                try recordsRepository.insertRecord(created)
                recordWrites[setID] = RecordWrite(recordID: created.persistentModelID,
                                                       written: value, previous: nil)
            } else {
                saved = false
            }
            lastRecord = RecordEvent(exercise: name, value: value, unit: unit, saved: saved)
            lastRecordSetID = setID
        } catch {
            print("Failed to save record: \(error)")
        }
    }

    /// Takes back what the undone set did to the records.
    private func revertRecord(ofSet setID: PersistentIdentifier) {
        if lastRecordSetID == setID {
            lastRecord = nil
            lastRecordSetID = nil
        }
        guard let write = recordWrites.removeValue(forKey: setID) else { return }
        do {
            // A record deleted or edited by hand since the write is the user's now.
            guard let record = try recordsRepository.record(id: write.recordID),
                  record.isAutomatic, record.count == write.written else { return }
            if let previous = write.previous {
                record.count = previous.count
                record.date = previous.date
                record.isAutomatic = previous.isAutomatic
                try recordsRepository.context.save()
            } else {
                try recordsRepository.removeRecord(record)
            }
        } catch {
            print("Failed to restore record: \(error)")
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
        // A workout screen is opening: sets may have changed elsewhere since the last one.
        historyCache = [:]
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
        undoLastSet(of: exercise, kind: card.kind)
        restTimer.stop()
    }

    /// Removes the last set of `exercise` and takes back its record. False when nothing changed.
    @discardableResult
    private func undoLastSet(of exercise: TrainingExercise, kind: WorkoutCardKind) -> Bool {
        do {
            return try undoLastSetOrThrow(of: exercise, kind: kind)
        } catch {
            print("Failed to undo set: \(error)")
            return false
        }
    }

    private func undoLastSetOrThrow(of exercise: TrainingExercise, kind: WorkoutCardKind) throws -> Bool {
        let setID = exercise.setLogs.max(by: { $0.index < $1.index })?.persistentModelID
        if let unit = Self.recordUnit(for: kind) {
            historyCache[HistoryKey(name: RecordDetector.normalized(exercise.name), unit: unit)] = nil
        }
        guard try repository.undoLastSet(for: exercise) else { return false }
        if let setID { revertRecord(ofSet: setID) }
        return true
    }
}
