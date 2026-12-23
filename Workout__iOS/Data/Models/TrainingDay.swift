//
//  TrainingDay.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import Foundation
import SwiftData

@Model
class TrainingDay {
    var date: Date = Date.now
    /// When this row was made on a device. Rows from before this property read `Date.distantPast`.
    var createdAt: Date = Date.distantPast

    /// Optional because CloudKit requires optional relationships. Keeps the store name `exercises`.
    /// `.nullify`, not `.cascade`: a synced day delete (for example `StoreMerger` removing an empty
    /// duplicate) must never take exercises with it on another device. Exercises without a day are
    /// ignored by the app. A user's own day delete removes the exercises explicitly
    /// (`TrainingRepository.deleteTrainingDay`).
    @Relationship(
        deleteRule: .nullify,
        originalName: "exercises",
        inverse: \TrainingExercise.trainingDay
    )
    var exercisesStore: [TrainingExercise]? = []

    var exercises: [TrainingExercise] {
        get { exercisesStore ?? [] }
        set { exercisesStore = newValue }
    }

    var status: TrainingDayStatus {
        var isCompleted = true

        exercises.forEach {
            if $0.setsDone < $0.sets {
                isCompleted = false
            }
        }

        if !isCompleted {
            let calendar = Calendar.current
            let comparisonResult = calendar.compare(
                Date(),
                to: date,
                toGranularity: .day
            )
            if comparisonResult == .orderedDescending {
                return .failed
            } else {
                return .pending
            }
        } else {
            return .completed
        }
    }

    init(date: Date) {
        self.date = date
        self.createdAt = Date()
    }
}

enum TrainingDayStatus: Int {
    case completed
    case pending
    case failed
}
