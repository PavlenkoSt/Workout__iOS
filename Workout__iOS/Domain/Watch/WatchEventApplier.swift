import Foundation
import os
import SwiftData

/// Applies events from the watch to the phone's store, each event once.
/// A log applies only to the next undone step, an undo only to the last done step, so a set
/// logged on both devices counts once and a late event never becomes an extra set.
@MainActor
final class WatchEventApplier {
    static let appliedIDsKey = "watch.appliedEventIDs"
    static let appliedIDsLimit = 500

    private static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    private let context: ModelContext
    private let workout: WorkoutViewModel
    private let gtg: GtgViewModel
    private let marks: WatchWorkoutMarks
    private let removeHealthWorkout: (String) -> Void
    private let defaults: UserDefaults

    init(context: ModelContext, workout: WorkoutViewModel, gtg: GtgViewModel, marks: WatchWorkoutMarks,
         removeHealthWorkout: @escaping (String) -> Void, defaults: UserDefaults = .standard) {
        self.context = context
        self.workout = workout
        self.gtg = gtg
        self.marks = marks
        self.removeHealthWorkout = removeHealthWorkout
        self.defaults = defaults
    }

    /// True when it changed data. An event seen before, or one that does not fit the store, changes nothing.
    @discardableResult
    func apply(_ event: WatchEvent) -> Bool {
        var applied = defaults.stringArray(forKey: Self.appliedIDsKey) ?? []
        let eventID = event.eventID.uuidString
        guard !applied.contains(eventID) else { return false }
        let changed = handle(event)
        applied.append(eventID)
        if applied.count > Self.appliedIDsLimit {
            applied.removeFirst(applied.count - Self.appliedIDsLimit)
        }
        defaults.set(applied, forKey: Self.appliedIDsKey)
        return changed
    }

    private func handle(_ event: WatchEvent) -> Bool {
        switch event.kind {
        case let .logSet(exerciseID, stepIndex, value):
            guard value > 0, let exercise = nextStep(exerciseID, stepIndex) else { return false }
            return workout.logFromWatch(exercise: exercise, value: value, at: event.at)
        case let .logHold(exerciseID, stepIndex, seconds):
            guard seconds > 0, let exercise = nextStep(exerciseID, stepIndex),
                  WorkoutCard.kind(for: exercise.type) == .seconds else { return false }
            return workout.logFromWatch(exercise: exercise, value: seconds, at: event.at)
        case let .undo(exerciseID, stepIndex):
            guard let exercise = exercise(exerciseID), exercise.setsDone == stepIndex + 1 else { return false }
            return workout.undoFromWatch(exercise: exercise)
        case let .gtgLog(planID, value):
            guard value > 0, let plan = plan(planID) else { return false }
            let before = plan.sets.count
            gtg.log(plan, value: value, at: event.at)
            return plan.sets.count > before
        case let .workoutStarted(dayKey):
            marks.markStarted(dayKey: dayKey, at: event.at)
            return true
        case let .workoutRecorded(dayKey, _, _):
            marks.markRecorded(dayKey: dayKey, at: event.at)
            removeHealthWorkout(dayKey)
            return true
        }
    }

    /// The exercise when `stepIndex` is its next undone step.
    private func nextStep(_ exerciseID: String, _ stepIndex: Int) -> TrainingExercise? {
        guard let exercise = exercise(exerciseID),
              exercise.setsDone == stepIndex, stepIndex < exercise.sets else { return nil }
        return exercise
    }

    /// nil for an unknown, deleted or orphaned row.
    private func exercise(_ watchID: String) -> TrainingExercise? {
        guard let id = WatchIDs.identifier(from: watchID) else {
            Self.logger.error("Skipped a watch event: bad exercise id")
            return nil
        }
        do {
            var descriptor = FetchDescriptor<TrainingExercise>(predicate: #Predicate { $0.persistentModelID == id })
            descriptor.fetchLimit = 1
            guard let exercise = try context.fetch(descriptor).first, !exercise.isDeleted,
                  exercise.trainingDay != nil else {
                Self.logger.info("Skipped a watch event: the exercise is gone")
                return nil
            }
            return exercise
        } catch {
            Self.logger.error("Failed to fetch a watch exercise: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func plan(_ planID: String) -> GtgPlan? {
        guard let uuid = UUID(uuidString: planID) else { return nil }
        do {
            var descriptor = FetchDescriptor<GtgPlan>(predicate: #Predicate { $0.id == uuid })
            descriptor.fetchLimit = 1
            return try context.fetch(descriptor).first
        } catch {
            Self.logger.error("Failed to fetch a watch GtG plan: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
