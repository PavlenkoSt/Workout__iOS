//
//  ProgramEnrollment.swift
//  Workout__iOS
//

import Foundation
import SwiftData

/// One run of a catalog program. Its sessions are the exercises that carry `id`
/// in `TrainingExercise.programEnrollmentID`.
/// Every stored property has a default, so adding the model is an additive schema change.
@Model
final class ProgramEnrollment {
    var id: UUID = UUID()
    var programID: String = ""
    var startDate: Date = Date.distantPast
    /// 1 = Monday … 7 = Sunday, sorted.
    var weekdaysRaw: [Int] = []
    var isPaused: Bool = false
    var isFinished: Bool = false
    var isCompletionDismissed: Bool = false
    var createdAt: Date = Date()

    var weekdays: Set<Int> {
        get { Set(weekdaysRaw) }
        set { weekdaysRaw = newValue.sorted() }
    }

    init(programID: String, startDate: Date, weekdays: Set<Int>, createdAt: Date = Date()) {
        self.programID = programID
        self.startDate = startDate
        self.weekdaysRaw = weekdays.sorted()
        self.createdAt = createdAt
    }
}
