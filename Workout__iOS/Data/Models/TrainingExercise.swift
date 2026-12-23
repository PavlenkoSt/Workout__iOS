//
//  TrainingExercise.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import Foundation
import SwiftData

@Model
class TrainingExercise {
    var order: Int = 0
    var name: String = ""
    var sets: Int = 0
    var setsDone: Int = 0
    var reps: Int = 0
    var rest: Int = 0
    var type: ExerciseType = ExerciseType.dynamic

    var trainingDay: TrainingDay?

    /// Optional because CloudKit requires optional relationships. Keeps the store name `setLogs`.
    @Relationship(deleteRule: .cascade, originalName: "setLogs", inverse: \SetLog.exercise)
    var setLogsStore: [SetLog]? = []

    var setLogs: [SetLog] {
        get { setLogsStore ?? [] }
        set { setLogsStore = newValue }
    }
    var ladderGroupID: UUID? = nil
    /// Set on exercises that a program added: the `ProgramEnrollment` and its 0-based session.
    var programEnrollmentID: UUID? = nil
    var programSessionIndex: Int? = nil

    init(
        name: String,
        order: Int = 0,
        sets: Int,
        reps: Int,
        rest: Int,
        setsDone: Int = 0,
        trainingDay: TrainingDay,
        type: ExerciseType
    ) {
        self.name = name
        self.order = order
        self.rest = rest
        self.reps = reps
        self.sets = sets
        self.setsDone = setsDone
        self.trainingDay = trainingDay
        self.type = type
    }
}

enum ExerciseType: Int, Codable {
    case dynamic
    case staticType
    case ladder
    case warmup
    case flexibilitySession
    case handBalanceSession
}
