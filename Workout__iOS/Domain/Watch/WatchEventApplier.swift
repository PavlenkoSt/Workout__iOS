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

    /// What happened to one event.
    enum Outcome {
        /// It changed data.
        case applied
        /// It never can apply (duplicate step, step already done, unknown or deleted id, wrong kind).
        case skipped
    }

    /// True when it changed data. An event seen before, or one that does not fit the store, changes nothing.
    /// An event that failed with a store error is not remembered, so a retry can still apply it.
    @discardableResult
    func apply(_ event: WatchEvent) -> Bool {
        apply(event, handler: handle)
    }

    /// `apply(_:)` with the per-kind work replaced (for tests).
    @discardableResult
    func apply(_ event: WatchEvent, handler: (WatchEvent) throws -> Outcome) -> Bool {
        var applied = defaults.stringArray(forKey: Self.appliedIDsKey) ?? []
        let eventID = event.eventID.uuidString
        guard !applied.contains(eventID) else { return false }
        let outcome: Outcome
        do {
            outcome = try handler(event)
        } catch {
            Self.logger.error("Failed to apply a watch event: \(error.localizedDescription, privacy: .public)")
            // A failed save leaves its inserts and changes in the context; drop them, so the retry
            // starts clean (no second GtG set, no step that looks done). Note: this also drops every
            // other unsaved change in the same (main) context.
            context.rollback()
            return false
        }
        applied.append(eventID)
        if applied.count > Self.appliedIDsLimit {
            applied.removeFirst(applied.count - Self.appliedIDsLimit)
        }
        defaults.set(applied, forKey: Self.appliedIDsKey)
        return outcome == .applied
    }

    private func handle(_ event: WatchEvent) throws -> Outcome {
        switch event.kind {
        case let .logSet(exerciseID, stepIndex, value):
            // Holds come as `logHold`, with the seconds held.
            guard value > 0, let exercise = try nextStep(exerciseID, stepIndex),
                  WorkoutCard.kind(for: exercise.type) != .seconds else { return .skipped }
            return try workout.logFromWatch(exercise: exercise, value: value, at: event.at) ? .applied : .skipped
        case let .logHold(exerciseID, stepIndex, seconds):
            guard seconds > 0, let exercise = try nextStep(exerciseID, stepIndex),
                  WorkoutCard.kind(for: exercise.type) == .seconds else { return .skipped }
            return try workout.logFromWatch(exercise: exercise, value: seconds, at: event.at) ? .applied : .skipped
        case let .undo(exerciseID, stepIndex):
            guard let exercise = try exercise(exerciseID), exercise.setsDone == stepIndex + 1 else { return .skipped }
            return try workout.undoFromWatch(exercise: exercise) ? .applied : .skipped
        case let .gtgLog(planID, value):
            // A paused plan takes no sets.
            guard value > 0, let plan = try plan(planID), plan.isActive else { return .skipped }
            return try gtg.logOrThrow(plan, value: value, at: event.at) ? .applied : .skipped
        case let .workoutStarted(dayKey):
            marks.markStarted(dayKey: dayKey, at: event.at)
            return .applied
        case let .workoutRecorded(dayKey, _, _):
            marks.markRecorded(dayKey: dayKey, at: event.at)
            removeHealthWorkout(dayKey)
            return .applied
        }
    }

    /// The exercise when `stepIndex` is its next undone step.
    private func nextStep(_ exerciseID: String, _ stepIndex: Int) throws -> TrainingExercise? {
        guard let exercise = try exercise(exerciseID),
              exercise.setsDone == stepIndex, stepIndex < exercise.sets else { return nil }
        return exercise
    }

    /// nil for an unknown, deleted or orphaned row. Throws when the fetch fails.
    private func exercise(_ watchID: String) throws -> TrainingExercise? {
        guard let id = WatchIDs.identifier(from: watchID) else {
            Self.logger.error("Skipped a watch event: bad exercise id")
            return nil
        }
        var descriptor = FetchDescriptor<TrainingExercise>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        guard let exercise = try context.fetch(descriptor).first, !exercise.isDeleted,
              exercise.trainingDay != nil else {
            Self.logger.info("Skipped a watch event: the exercise is gone")
            return nil
        }
        return exercise
    }

    /// nil for an unknown plan. Throws when the fetch fails.
    private func plan(_ planID: String) throws -> GtgPlan? {
        guard let uuid = UUID(uuidString: planID) else { return nil }
        var descriptor = FetchDescriptor<GtgPlan>(predicate: #Predicate { $0.id == uuid })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
