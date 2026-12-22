//
//  GtgSet.swift
//  Workout__iOS
//

import Foundation
import SwiftData

/// One logged GtG set. `value` is reps or seconds, per the plan's unit.
@Model
final class GtgSet {
    var value: Int = 0
    var loggedAt: Date = Date()
    var plan: GtgPlan?

    init(value: Int, loggedAt: Date, plan: GtgPlan? = nil) {
        self.value = value
        self.loggedAt = loggedAt
        self.plan = plan
    }
}
