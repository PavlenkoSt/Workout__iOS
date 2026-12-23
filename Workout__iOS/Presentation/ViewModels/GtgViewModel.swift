import Combine
import Foundation
import SwiftData

enum GtgCreateResult: Equatable {
    case created
    /// A free user already has `MonetizationConfig.freeGtgPlanLimit` active plans.
    case needsPro
}

/// The fields of the plan sheet, for a new plan or an edit.
struct GtgPlanFields: Equatable {
    var name: String
    var unit: GtgUnit
    var max: Int?
    var perSet: Int
    var setsGoal: Int
    var remindersOn: Bool
    /// Minutes from midnight.
    var windowStart: Int
    /// Minutes from midnight.
    var windowEnd: Int
    var interval: Int
}

/// GtG plans: create, log, retest, pause and delete. Every change re-plans the reminders.
/// The free limit counts active plans: paused plans may stay, but a second active plan
/// (created or resumed) needs Pro.
@MainActor
final class GtgViewModel: ObservableObject {
    static let intervals = [30, 45, 60, 90, 120]
    static let setsGoalRange = 1...30

    /// Set by the owner of the monetization state.
    var isPro = false

    private let repository: GtgRepository
    private let reminders: GtgReminders?
    private let calendar: Calendar
    private let now: () -> Date

    /// The latest re-plan, so tests can wait for it.
    private(set) var lastReplan: Task<Void, Never>?

    init(repository: GtgRepository, reminders: GtgReminders?, calendar: Calendar = .current,
         now: @escaping () -> Date = Date.init) {
        self.repository = repository
        self.reminders = reminders
        self.calendar = calendar
        self.now = now
    }

    private var plans: [GtgPlan] { (try? repository.plans()) ?? [] }

    var activePlanCount: Int { plans.filter(\.isActive).count }

    /// True when one more active plan is allowed.
    var canActivateAnotherPlan: Bool {
        isPro || activePlanCount < MonetizationConfig.freeGtgPlanLimit
    }

    /// `perSet` nil fills it from the max (50 %), or 1 without a max.
    @discardableResult
    func create(name: String, unit: GtgUnit, max: Int?, perSet: Int? = nil, setsGoal: Int = 8,
                remindersOn: Bool = false, windowStart: Int = 540, windowEnd: Int = 1200,
                interval: Int = 60) -> GtgCreateResult {
        guard canActivateAnotherPlan else { return .needsPro }
        let date = now()
        let plan = GtgPlan(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            unit: unit,
            perSet: Swift.max(1, perSet ?? max.map(GtgProgress.perSet(fromMax:)) ?? 1),
            setsGoal: setsGoal,
            maxValue: max,
            maxTestedAt: max == nil ? nil : date,
            remindersOn: remindersOn,
            windowStart: windowStart,
            windowEnd: windowEnd,
            intervalMinutes: interval,
            createdAt: date,
            order: (plans.map(\.order).max() ?? -1) + 1
        )
        do {
            try repository.add(plan)
        } catch {
            print("Error on add GtG plan. Error \(error.localizedDescription)")
        }
        replan()
        return .created
    }

    @discardableResult
    func create(_ fields: GtgPlanFields) -> GtgCreateResult {
        create(name: fields.name, unit: fields.unit, max: fields.max, perSet: fields.perSet,
               setsGoal: fields.setsGoal, remindersOn: fields.remindersOn, windowStart: fields.windowStart,
               windowEnd: fields.windowEnd, interval: fields.interval)
    }

    /// A changed max counts as a new test.
    func update(_ plan: GtgPlan, with fields: GtgPlanFields) {
        plan.name = fields.name.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.unit = fields.unit
        if fields.max != plan.maxValue {
            plan.maxValue = fields.max
            plan.maxTestedAt = fields.max == nil ? nil : now()
        }
        plan.perSet = max(1, fields.perSet)
        plan.setsGoal = fields.setsGoal
        plan.remindersOn = fields.remindersOn
        plan.windowStart = fields.windowStart
        plan.windowEnd = fields.windowEnd
        plan.intervalMinutes = fields.interval
        save()
    }

    /// Logs one set at `date` (nil: now); nil value logs the plan's per-set value.
    func log(_ plan: GtgPlan, value: Int? = nil, at date: Date? = nil) {
        do {
            try logOrThrow(plan, value: value ?? plan.perSet, at: date ?? now())
        } catch {
            print("Error on log GtG set. Error \(error.localizedDescription)")
            replan()
        }
    }

    /// Logs one set of `value` at `date`. False, and nothing logged, for a value under 1.
    /// Throws when the store fails (the watch then retries the event).
    @discardableResult
    func logOrThrow(_ plan: GtgPlan, value: Int, at date: Date) throws -> Bool {
        guard value > 0 else { return false }
        try repository.logSet(plan, value: value, at: date)
        replan()
        return true
    }

    func deleteSet(_ set: GtgSet) {
        do {
            try repository.deleteSet(set)
        } catch {
            print("Error on delete GtG set. Error \(error.localizedDescription)")
        }
        replan()
    }

    /// Stores the new max and its date; per set becomes 50 % of it unless `perSet` is given.
    func updateMax(_ plan: GtgPlan, max: Int, perSet: Int? = nil) {
        plan.maxValue = max
        plan.maxTestedAt = now()
        plan.perSet = Swift.max(1, perSet ?? GtgProgress.perSet(fromMax: max))
        save()
    }

    /// Pauses or resumes. Returns false, and changes nothing, when a resume needs Pro.
    @discardableResult
    func setPaused(_ plan: GtgPlan, _ paused: Bool) -> Bool {
        if !paused && !plan.isActive && !canActivateAnotherPlan { return false }
        plan.isActive = !paused
        save()
        return true
    }

    func delete(_ plan: GtgPlan) {
        do {
            try repository.delete(plan)
        } catch {
            print("Error on delete GtG plan. Error \(error.localizedDescription)")
        }
        replan()
    }

    // MARK: - Presentation helpers

    /// One station colour per plan, by plan order over all plans (paused included), so a
    /// plan keeps its colour when another plan pauses. Reps and hold types cycle lime, orange, green.
    static func stations(for plans: [GtgPlan]) -> [UUID: StationColor] {
        let sorted = plans.sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
        let colors = Stations.colors(forTypes: sorted.map { $0.unit == .sec ? .staticType : .dynamic })
        return Dictionary(uniqueKeysWithValues: zip(sorted.map(\.id), colors))
    }

    static func icon(for plan: GtgPlan) -> ExerciseIcon {
        plan.unit == .sec ? .hold : .reps
    }

    /// "8 reps" or "8 s".
    static func amount(_ value: Int, unit: GtgUnit) -> String {
        unit == .sec ? "\(value) s" : "\(value) reps"
    }

    // MARK: - Private

    private func save() {
        do {
            try repository.save()
        } catch {
            print("Error on save GtG plan. Error \(error.localizedDescription)")
        }
        replan()
    }

    private func replan() {
        guard let reminders else { return }
        lastReplan = Task { await reminders.replanAll() }
    }
}
