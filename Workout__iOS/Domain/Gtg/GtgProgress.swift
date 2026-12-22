import Foundation

/// Day progress and history of a GtG plan. "Today" is the day of `now` in `calendar`.
enum GtgProgress {
    static let retestAfterDays = 14

    /// Half of the max, rounded, at least 1.
    static func perSet(fromMax max: Int) -> Int {
        Swift.max(1, Int((Double(max) * 0.5).rounded()))
    }

    /// Oldest first.
    static func setsToday(_ plan: GtgPlan, now: Date, calendar: Calendar) -> [GtgSet] {
        plan.sets
            .filter { calendar.isDate($0.loggedAt, inSameDayAs: now) }
            .sorted { $0.loggedAt < $1.loggedAt }
    }

    /// The last `days` days ending today, oldest first, days without sets included.
    static func dayTotals(_ plan: GtgPlan, days: Int, now: Date, calendar: Calendar) -> [(day: Date, total: Int, sets: Int)] {
        let byDay = setsByDay(plan, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        return (0..<max(0, days)).reversed().map { back in
            let day = self.day(back, before: today, calendar: calendar)
            let sets = byDay[day] ?? []
            return (day: day, total: sets.reduce(0) { $0 + $1.value }, sets: sets.count)
        }
    }

    /// Consecutive days with the set goal met. Today counts only once it is met,
    /// and an unmet today does not break the run.
    static func streak(_ plan: GtgPlan, now: Date, calendar: Calendar) -> Int {
        guard plan.setsGoal > 0 else { return 0 }
        let byDay = setsByDay(plan, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        func met(_ day: Date) -> Bool { (byDay[day]?.count ?? 0) >= plan.setsGoal }

        var streak = met(today) ? 1 : 0
        var back = 1
        while met(day(back, before: today, calendar: calendar)) {
            streak += 1
            back += 1
        }
        return streak
    }

    static func bestDayTotal(_ plan: GtgPlan, calendar: Calendar) -> Int {
        setsByDay(plan, calendar: calendar).values
            .map { $0.reduce(0) { $0 + $1.value } }
            .max() ?? 0
    }

    static func needsRetest(_ plan: GtgPlan, now: Date) -> Bool {
        guard let testedAt = plan.maxTestedAt else { return true }
        return now.timeIntervalSince(testedAt) > TimeInterval(retestAfterDays * 24 * 60 * 60)
    }

    private static func setsByDay(_ plan: GtgPlan, calendar: Calendar) -> [Date: [GtgSet]] {
        Dictionary(grouping: plan.sets) { calendar.startOfDay(for: $0.loggedAt) }
    }

    /// Start of the day `back` days before `today`, safe across clock changes.
    private static func day(_ back: Int, before today: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: -back, to: today)!)
    }
}
