//
//  GtgRepository.swift
//  Workout__iOS
//

import Foundation
import SwiftData

@MainActor
final class GtgRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// All plans, paused ones included, by `order` and then creation.
    func plans() throws -> [GtgPlan] {
        try context.fetch(FetchDescriptor<GtgPlan>(
            sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)]
        ))
    }

    func add(_ plan: GtgPlan) throws {
        context.insert(plan)
        try context.save()
    }

    /// Its sets go with it.
    func delete(_ plan: GtgPlan) throws {
        context.delete(plan)
        try context.save()
    }

    func logSet(_ plan: GtgPlan, value: Int, at date: Date) throws {
        let set = GtgSet(value: value, loggedAt: date)
        context.insert(set)
        set.plan = plan
        try context.save()
    }

    func deleteSet(_ set: GtgSet) throws {
        // Unlink first, so `plan.sets` is current before the caller reads it again.
        set.plan?.sets.removeAll { $0.persistentModelID == set.persistentModelID }
        context.delete(set)
        try context.save()
    }

    func save() throws {
        try context.save()
    }
}
