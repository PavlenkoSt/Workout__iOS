//
//  utils.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 08.12.2025.
//

import Foundation
import SwiftData

func getTrainingDayForPreview() -> TrainingDay {
    let trainingDay: TrainingDay = TrainingDay(date: Date())

    let exercises: [TrainingExercise] = [
        TrainingExercise(
            name: "Push ups",
            sets: 4,
            reps: 12,
            rest: 120,
            trainingDay: trainingDay,
            type: ExerciseType.dynamic
        ),
        TrainingExercise(
            name: "Pull ups",
            sets: 2,
            reps: 20,
            rest: 60,
            trainingDay: trainingDay,
            type: ExerciseType.dynamic
        ),
    ]
    trainingDay.exercises = exercises

    return trainingDay
}

func getExerciseName(exercise: TrainingExercise) -> String {
    if exercise.type == .flexibilitySession {
        return "Flexibility session"
    } else if exercise.type == .handBalanceSession {
        return "Hand balance session"
    } else if exercise.type == .warmup {
        return "Warmup"
    } else {
        return exercise.name
    }
}

#if DEBUG

/// Sample days for Home previews.
@MainActor
enum HomePreviewData {
    /// The sketch day: Warmup done, Pull-ups ladder 1 → 5 with 3 rungs done, Dips 3 × 10, Hand balance.
    static func day(in context: ModelContext, date: Date = Date().startOfDay) -> TrainingDay {
        let day = TrainingDay(date: date)
        context.insert(day)
        var exercises: [TrainingExercise] = [
            TrainingExercise(name: "Warmup", order: 0, sets: 1, reps: 1, rest: 0, setsDone: 1,
                             trainingDay: day, type: .warmup)
        ]
        let group = UUID()
        for rung in 1...5 {
            let ex = TrainingExercise(name: "Pull-ups", order: rung, sets: 1, reps: rung, rest: 90,
                                      setsDone: rung <= 3 ? 1 : 0, trainingDay: day, type: .dynamic)
            ex.ladderGroupID = group
            exercises.append(ex)
        }
        exercises.append(TrainingExercise(name: "Dips", order: 6, sets: 3, reps: 10, rest: 90,
                                          trainingDay: day, type: .dynamic))
        exercises.append(TrainingExercise(name: "Hand balance", order: 7, sets: 1, reps: 1, rest: 0,
                                          trainingDay: day, type: .handBalanceSession))
        exercises.forEach(context.insert)
        day.exercises = exercises
        return day
    }

    /// Ten exercises with long names, for truncation and station colour cycling.
    static func longDay(in context: ModelContext) -> TrainingDay {
        let day = TrainingDay(date: Date().startOfDay)
        context.insert(day)
        let names = [
            "Explosive chest-to-bar pull-ups with a pause at the top",
            "Muscle-up", "L-sit", "Отжимания на брусьях", "Archer push-ups on the low bar",
            "Pistol squats, alternating legs, slow negative", "Hanging leg raises",
            "Australian rows", "Handstand hold against the wall", "Dead hang",
        ]
        let exercises = names.enumerated().map { index, name in
            TrainingExercise(name: name, order: index, sets: 4, reps: index.isMultiple(of: 3) ? 30 : 8,
                             rest: 120, setsDone: index % 5, trainingDay: day,
                             type: index.isMultiple(of: 3) ? .staticType : .dynamic)
        }
        exercises.forEach(context.insert)
        day.exercises = exercises
        return day
    }
}
#endif
