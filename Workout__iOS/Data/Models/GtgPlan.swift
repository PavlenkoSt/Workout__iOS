//
//  GtgPlan.swift
//  Workout__iOS
//

import Foundation
import SwiftData

enum GtgUnit: Int {
    case reps = 0
    case sec = 1
}

/// One grease-the-groove exercise: sub-maximal sets spread across the day.
/// Every stored property has a default, so adding the model is an additive schema change.
@Model
final class GtgPlan {
    var id: UUID = UUID()
    var name: String = ""
    var unitRaw: Int = 0
    var perSet: Int = 1
    var setsGoal: Int = 8
    var maxValue: Int?
    var maxTestedAt: Date?
    var remindersOn: Bool = false
    /// Minutes from midnight.
    var windowStart: Int = 540
    /// Minutes from midnight.
    var windowEnd: Int = 1200
    var intervalMinutes: Int = 60
    var isActive: Bool = true
    var createdAt: Date = Date()
    var order: Int = 0

    /// Optional because CloudKit requires optional relationships. Keeps the store name `sets`.
    @Relationship(deleteRule: .cascade, originalName: "sets", inverse: \GtgSet.plan)
    var setsStore: [GtgSet]? = []

    var sets: [GtgSet] {
        get { setsStore ?? [] }
        set { setsStore = newValue }
    }

    var unit: GtgUnit {
        get { GtgUnit(rawValue: unitRaw) ?? .reps }
        set { unitRaw = newValue.rawValue }
    }

    init(
        name: String,
        unit: GtgUnit,
        perSet: Int,
        setsGoal: Int = 8,
        maxValue: Int? = nil,
        maxTestedAt: Date? = nil,
        remindersOn: Bool = false,
        windowStart: Int = 540,
        windowEnd: Int = 1200,
        intervalMinutes: Int = 60,
        isActive: Bool = true,
        createdAt: Date = Date(),
        order: Int = 0
    ) {
        self.name = name
        self.unitRaw = unit.rawValue
        self.perSet = perSet
        self.setsGoal = setsGoal
        self.maxValue = maxValue
        self.maxTestedAt = maxTestedAt
        self.remindersOn = remindersOn
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.intervalMinutes = intervalMinutes
        self.isActive = isActive
        self.createdAt = createdAt
        self.order = order
    }
}
