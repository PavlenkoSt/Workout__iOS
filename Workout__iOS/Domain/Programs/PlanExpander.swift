import Foundation

/// Turns a catalog exercise list into `TrainingExercise` rows for a day.
enum PlanExpander {
    /// The rows have consecutive `order` values from `startingOrder`. This does not insert them
    /// into a model context; the caller saves them.
    static func exercises(
        for plan: [PlanExercise],
        in day: TrainingDay,
        startingOrder: Int,
        includeWarmup: Bool
    ) -> [TrainingExercise] {
        var rows: [TrainingExercise] = []

        func append(_ name: String, sets: Int, reps: Int, rest: Int, type: ExerciseType) {
            rows.append(
                TrainingExercise(
                    name: name,
                    order: startingOrder + rows.count,
                    sets: sets,
                    reps: reps,
                    rest: rest,
                    trainingDay: day,
                    type: type
                )
            )
        }

        if includeWarmup {
            append("Warm-up", sets: 1, reps: 1, rest: 0, type: .warmup)
        }

        for exercise in plan {
            switch exercise.kind {
            case let .reps(sets, reps, rest):
                append(exercise.name, sets: sets, reps: reps, rest: rest, type: .dynamic)
            case let .hold(sets, seconds, rest):
                append(exercise.name, sets: sets, reps: seconds, rest: rest, type: .staticType)
            case let .ladder(from, to, rest, count):
                let ladder = LadderExerciseSubmitResult(
                    name: exercise.name, from: from, to: to, step: 1, rest: rest)
                for _ in 0..<count {
                    rows += TrainingViewModel.makeLadderExercises(
                        from: ladder,
                        trainingDay: day,
                        startingOrder: startingOrder + rows.count
                    )
                }
            case let .session(type):
                append(exercise.name, sets: 1, reps: 1, rest: 0, type: type)
            }
        }

        return rows
    }
}
