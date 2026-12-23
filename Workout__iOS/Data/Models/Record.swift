//
//  Record.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import Foundation
import SwiftData

@Model
class RecordModel {
    var exercise: String = ""
    var count: Int = 0
    var unit: RecordUnit = RecordUnit.reps
    var date: Date = Date.now
    /// Written by the app from a logged set, not typed by the user.
    var isAutomatic: Bool = false

    init(exercise: String, count: Int, unit: RecordUnit, date: Date, isAutomatic: Bool = false) {
        self.exercise = exercise
        self.count = count
        self.unit = unit
        self.date = date
        self.isAutomatic = isAutomatic
    }
}

enum RecordUnit: Int, Codable {
    case reps
    case sec
    case min
    case km
}
