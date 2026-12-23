//
//  utils.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 08.12.2025.
//

import Foundation
import SwiftData

func getExerciseName(exercise: TrainingExercise) -> String {
    if exercise.type == .flexibilitySession {
        return "Flexibility session"
    } else if exercise.type == .handBalanceSession {
        return "Hand balance session"
    } else if exercise.type == .warmup {
        return "Warm-up"
    } else {
        return exercise.name
    }
}

/// Home renders from values that can outlive a delete for one pass (a captured list header, a
/// `@Query` that has not refreshed yet). A deleted or detached model must never be read then:
/// its attributes are gone and SwiftData traps. These helpers drop such models.
enum HomeLive {
    /// False for a model that is deleted, or detached from its context by a saved delete.
    static func isLive(_ model: some PersistentModel) -> Bool {
        !model.isDeleted && model.modelContext != nil
    }

    /// The day, or nil when it is gone.
    static func day(_ day: TrainingDay?) -> TrainingDay? {
        day.flatMap { isLive($0) ? $0 : nil }
    }

    /// The live exercises of a list, in their order.
    static func exercises(_ exercises: [TrainingExercise]) -> [TrainingExercise] {
        exercises.filter(isLive)
    }

    /// The live exercises of a live day, by `order`; empty for a day that is gone.
    static func exercises(of day: TrainingDay?) -> [TrainingExercise] {
        guard let day = Self.day(day) else { return [] }
        return exercises(day.exercises).sorted { $0.order < $1.order }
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
