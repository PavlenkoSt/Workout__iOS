//
//  PresetExercise.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import Foundation
import SwiftData

@Model
class PresetExercise {
    var order: Int = 0
    var name: String = ""
    var sets: Int = 0
    var reps: Int = 0
    var rest: Int = 0
    var type: ExerciseType = ExerciseType.dynamic
    var ladderGroupID: UUID? = nil

    var preset: Preset?

    init(
        name: String,
        order: Int = 0,
        sets: Int,
        reps: Int,
        rest: Int,
        preset: Preset,
        type: ExerciseType
    ) {
        self.name = name
        self.order = order
        self.rest = rest
        self.reps = reps
        self.sets = sets
        self.preset = preset
        self.type = type
    }
}
