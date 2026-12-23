//
//  Preset.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import Foundation
import SwiftData

@Model
class Preset {
    var name: String = ""
    var order: Int = 0

    /// Optional because CloudKit requires optional relationships. Keeps the store name `exercises`.
    @Relationship(
        deleteRule: .cascade,
        originalName: "exercises",
        inverse: \PresetExercise.preset
    )
    var exercisesStore: [PresetExercise]? = []

    var exercises: [PresetExercise] {
        get { exercisesStore ?? [] }
        set { exercisesStore = newValue }
    }

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }
}
