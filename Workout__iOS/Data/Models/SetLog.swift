//
//  SetLog.swift
//  Workout__iOS
//

import Foundation
import SwiftData

/// One completed set. `value` is reps for dynamic, seconds for static, 1 for sessions.
/// `index` is 0-based within the exercise.
@Model
final class SetLog {
    var index: Int = 0
    var value: Int = 0
    var loggedAt: Date = Date.now
    var exercise: TrainingExercise?

    init(index: Int, value: Int, loggedAt: Date, exercise: TrainingExercise) {
        self.index = index
        self.value = value
        self.loggedAt = loggedAt
        self.exercise = exercise
    }
}
