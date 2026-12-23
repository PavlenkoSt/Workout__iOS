//
//  TrainingViewModel.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 08.12.2025.
//

import Combine
import Foundation
import SwiftData
import SwiftUI

@MainActor
class TrainingViewModel: ObservableObject {
    private let repository: TrainingRepository
    private let presetsRepository: PresetsRepository

    init(
        repository: TrainingRepository,
        presetsRepository: PresetsRepository
    ) {
        self.repository = repository
        self.presetsRepository = presetsRepository
    }

    func setContext(_ context: ModelContext) {
        self.repository.updateContext(context)
        self.presetsRepository.updateContext(context)
    }

    func deleteExercise(_ exercise: TrainingExercise) {
        Task {
            do {
                try await repository.deleteExercise(exercise)
            } catch {
                print("Failed to delete default exercise. Error: \(error)")
            }
        }
    }

    /// Deletes several exercises in one pass (all rungs of a ladder).
    func deleteExercises(_ exercises: [TrainingExercise]) {
        do {
            try repository.deleteExercises(exercises)
        } catch {
            print("Failed to delete exercises. Error: \(error)")
        }
    }

    /// Moves whole cards (a ladder moves with all its rungs) and saves the new order.
    func moveCards(
        in exercises: [TrainingExercise],
        from source: IndexSet,
        to destination: Int
    ) {
        Self.reorderCards(exercises, from: source, to: destination)
        saveChanges()
    }

    /// Moves cards by card index and renumbers `order` for the whole day.
    /// Rungs of a ladder stay together and keep their order inside the group.
    static func reorderCards(
        _ exercises: [TrainingExercise],
        from source: IndexSet,
        to destination: Int
    ) {
        var cards = WorkoutCard.makeCards(from: exercises)
        cards.move(fromOffsets: source, toOffset: destination)
        for (index, exercise) in cards.flatMap(\.exercises).enumerated()
        where exercise.order != index {
            exercise.order = index
        }
    }

    func addDefaultExercise(
        date: Date,
        exerciseFormResult: DefaultExerciseSubmitResult
    ) {
        Task {
            do {
                let trainingDayExists = try? await repository.getTrainingDay(
                    date: date
                )

                if let trainingDay = trainingDayExists {
                    let exercise = TrainingExercise(
                        name: exerciseFormResult.name,
                        order: nextExerciseOrder(for: trainingDay),
                        sets: exerciseFormResult.sets,
                        reps: exerciseFormResult.reps,
                        rest: exerciseFormResult.rest,
                        trainingDay: trainingDay,
                        type: exerciseFormResult.exerciseType
                    )

                    try await repository.addExercise(exercise)
                } else {
                    let trainingDay = TrainingDay(date: date)

                    try await repository.addTrainingDay(trainingDay)

                    let warmup = TrainingExercise(
                        name: "Warmup",
                        sets: 1,
                        reps: 1,
                        rest: 0,
                        trainingDay: trainingDay,
                        type: ExerciseType.warmup
                    )
                    let exercise = TrainingExercise(
                        name: exerciseFormResult.name,
                        order: 1,
                        sets: exerciseFormResult.sets,
                        reps: exerciseFormResult.reps,
                        rest: exerciseFormResult.rest,
                        trainingDay: trainingDay,
                        type: exerciseFormResult.exerciseType
                    )
                    try await repository.addExercise(warmup)
                    try await repository.addExercise(exercise)
                }
            } catch {
                print("Failed to add default exercise. Error: \(error)")
            }
        }
    }

    func addLadderExercise(
        date: Date,
        exerciseFormResult: LadderExerciseSubmitResult
    ) {
        Task {
            do {
                let trainingDayExists = try? await repository.getTrainingDay(
                    date: date
                )

                if let trainingDay = trainingDayExists {
                    let exercises = Self.makeLadderExercises(
                        from: exerciseFormResult,
                        trainingDay: trainingDay,
                        startingOrder: nextExerciseOrder(for: trainingDay)
                    )

                    try await repository.addExercises(exercises)
                } else {
                    let trainingDay = TrainingDay(date: date)

                    let warmup = TrainingExercise(
                        name: "Warmup",
                        sets: 1,
                        reps: 1,
                        rest: 0,
                        trainingDay: trainingDay,
                        type: ExerciseType.warmup
                    )

                    let exercises = Self.makeLadderExercises(
                        from: exerciseFormResult,
                        trainingDay: trainingDay,
                        startingOrder: 1
                    )

                    try await repository.addTrainingDay(trainingDay)
                    try await repository.addExercise(warmup)
                    try await repository.addExercises(exercises)
                }
            } catch {
                print("Failed to add ladder exercise. Error: \(error)")
            }
        }
    }

    func deleteTrainingDay(trainingDay: TrainingDay) {
        Task {
            do {
                try await repository.deleteTrainingDay(trainingDay: trainingDay)
            } catch {
                print("Failed to delete training day. Error: \(error)")
            }
        }
    }

    func addSimpleExercise(
        date: Date,
        exerciseFormResult: SimpleExerciseSubmitResult
    ) {
        Task {
            do {
                let trainingDayExists = try? await repository.getTrainingDay(
                    date: date
                )

                if let trainingDay = trainingDayExists {
                    let exercise = TrainingExercise(
                        name: "simple_exercise",
                        order: nextExerciseOrder(for: trainingDay),
                        sets: 1,
                        reps: 1,
                        rest: 1,
                        trainingDay: trainingDay,
                        type: exerciseFormResult.exerciseType
                    )

                    try await repository.addExercise(exercise)
                } else {
                    let trainingDay = TrainingDay(date: date)

                    let warmup = TrainingExercise(
                        name: "Warmup",
                        sets: 1,
                        reps: 1,
                        rest: 0,
                        trainingDay: trainingDay,
                        type: ExerciseType.warmup
                    )

                    let exercise = TrainingExercise(
                        name: "simple_exercise",
                        order: 1,
                        sets: 1,
                        reps: 1,
                        rest: 1,
                        trainingDay: trainingDay,
                        type: exerciseFormResult.exerciseType
                    )

                    try await repository.addTrainingDay(trainingDay)
                    try await repository.addExercise(warmup)
                    try await repository.addExercise(exercise)
                }
            } catch {
                print("Failed to add simple exercise. Error: \(error)")
            }
        }
    }

    func updateDefaultExercise(
        exerciseToEdit: TrainingExercise,
        exerciseFormResult: DefaultExerciseSubmitResult
    ) {
        exerciseToEdit.name = exerciseFormResult.name
        exerciseToEdit.reps = exerciseFormResult.reps
        exerciseToEdit.sets = exerciseFormResult.sets
        exerciseToEdit.rest = exerciseFormResult.rest
        exerciseToEdit.type = exerciseFormResult.exerciseType

        saveChanges()
    }

    func updateSimpleExercise(
        exerciseToEdit: TrainingExercise,
        exerciseFormResult: SimpleExerciseSubmitResult
    ) {
        exerciseToEdit.name = "simple_exercise"
        exerciseToEdit.reps = 1
        exerciseToEdit.sets = 1
        exerciseToEdit.rest = 1
        exerciseToEdit.type = exerciseFormResult.exerciseType

        saveChanges()
    }

    func incrementSet(_ exercise: TrainingExercise) {
        do {
            try repository.logSet(for: exercise, value: exercise.reps)
        } catch {
            print("Failed to log set. Error: \(error)")
        }
    }

    func decrementSet(_ exercise: TrainingExercise) {
        do {
            try repository.undoLastSet(for: exercise)
        } catch {
            print("Failed to undo set. Error: \(error)")
        }
    }

    func saveChanges() {
        Task {
            do {
                try await repository.save()
            } catch {
                print("Failed to save training changes. Error: \(error)")
            }
        }
    }

    func saveTrainingDayAsPreset(
        trainingDay: TrainingDay,
        saveAsPresetSubmitResult: SaveAsPresetSubmitResult
    ) {
        Task {
            do {
                let presets = try await presetsRepository.getPresets()
                let maxPresetOrder = presets.map { $0.order }.max()
                let preset = Preset(
                    name: saveAsPresetSubmitResult.name,
                    order: (maxPresetOrder ?? -1) + 1
                )

                try await presetsRepository.createPreset(preset)

                var presetExercises: [PresetExercise] = []

                trainingDay.exercises
                    .sorted(by: { $0.order < $1.order })
                    .forEach { exercise in
                        let presetExercise = PresetExercise(
                            name: exercise.name,
                            order: exercise.order,
                            sets: exercise.sets,
                            reps: exercise.reps,
                            rest: exercise.rest,
                            preset: preset,
                            type: exercise.type
                        )
                        presetExercise.ladderGroupID = exercise.ladderGroupID
                        presetExercises.append(presetExercise)
                    }

                try await presetsRepository.addExercisesToPreset(
                    presetExercises
                )
            } catch {
                print("Failed to save training day as preset. Error: \(error)")
            }
        }
    }

    static func makeLadderExercises(
        from exerciseFormResult: LadderExerciseSubmitResult,
        trainingDay: TrainingDay,
        startingOrder: Int,
        groupID: UUID = UUID()
    ) -> [TrainingExercise] {
        var exercises: [TrainingExercise] = []

        let shouldIncrement = exerciseFormResult.from < exerciseFormResult.to

        var current = exerciseFormResult.from

        repeat {
            exercises.append(
                TrainingExercise(
                    name: exerciseFormResult.name,
                    order: startingOrder + exercises.count,
                    sets: 1,
                    reps: current,
                    rest: exerciseFormResult.rest,
                    trainingDay: trainingDay,
                    type: ExerciseType.dynamic
                )
            )
            exercises[exercises.count - 1].ladderGroupID = groupID
            if shouldIncrement {
                current += exerciseFormResult.step
            } else {
                current -= exerciseFormResult.step
            }

        } while shouldIncrement
            ? current <= exerciseFormResult.to
            : current >= exerciseFormResult.to

        return exercises
    }

    // MARK: - Progress suggestions

    /// One suggestion per card of `day` that is still open for one: the day is today or later and
    /// no step of the card is done. Keyed by `WorkoutCard.id`.
    func suggestions(
        for day: TrainingDay,
        today: Date = Date(),
        dayLimit: Int = 90
    ) -> [PersistentIdentifier: ProgressSuggestion] {
        guard day.date >= Calendar.current.startOfDay(for: today) else { return [:] }
        let open = WorkoutCard.makeCards(from: day.exercises)
            .filter { card in card.kind != .session && !card.steps.contains(where: \.isDone) }
        guard !open.isEmpty else { return [:] }
        let pastDays: [TrainingDay]
        do {
            pastDays = try repository.trainingDays(before: day.date, limit: dayLimit)
        } catch {
            print("Failed to fetch past days for suggestions. Error: \(error)")
            return [:]
        }
        let pastCards = pastDays.map { WorkoutCard.makeCards(from: $0.exercises) }
        var result: [PersistentIdentifier: ProgressSuggestion] = [:]
        for card in open {
            result[card.id] = ProgressSuggestion.make(for: card, pastCards: pastCards)
        }
        return result
    }

    /// Writes the suggestion into the plan and saves. Does nothing when the suggestion no longer
    /// agrees with the card as it is now (the plan changed after the chip was computed).
    /// A ladder gets one more rung right after its last one; reps and holds get the new value.
    func apply(_ suggestion: ProgressSuggestion, to shownCard: WorkoutCard) {
        guard let day = shownCard.exercises.first?.trainingDay,
              suggestions(for: day)[shownCard.id] == suggestion,
              let card = WorkoutCard.makeCards(from: day.exercises).first(where: { $0.id == shownCard.id })
        else { return }
        switch suggestion {
        case let .ladder(_, newRung, _):
            // Unique orders first, in card sequence (a sync merge can leave two exercises on one
            // order), so the new rung lands directly after the last rung and the ladder stays one card.
            let sequence = WorkoutCard.makeCards(from: day.exercises).flatMap(\.exercises)
            guard let last = card.exercises.last,
                  let lastIndex = sequence.firstIndex(where: { $0 === last }) else { return }
            for (index, exercise) in sequence.enumerated() {
                let order = index > lastIndex ? index + 1 : index
                if exercise.order != order { exercise.order = order }
            }
            let rung = TrainingExercise(
                name: last.name,
                order: lastIndex + 1,
                sets: 1,
                reps: newRung,
                rest: last.rest,
                trainingDay: day,
                type: ExerciseType.dynamic
            )
            rung.ladderGroupID = last.ladderGroupID
            repository.context.insert(rung)
        case let .reps(value), let .hold(seconds: value):
            for exercise in card.exercises {
                exercise.reps = value
            }
        }
        do {
            try repository.context.save()
        } catch {
            print("Failed to apply suggestion. Error: \(error)")
        }
    }

    private func nextExerciseOrder(for trainingDay: TrainingDay) -> Int {
        (trainingDay.exercises.map { $0.order }.max() ?? -1) + 1
    }
}
