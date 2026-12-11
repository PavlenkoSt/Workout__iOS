import Foundation

/// Goal rules kept out of the views so tests can reach them.
enum GoalsLogic {
    /// 0...1; 0 when target <= 0.
    static func progress(count: Int, target: Int) -> Double {
        guard target > 0 else { return 0 }
        return min(1, max(0, Double(count) / Double(target)))
    }

    static func pending(_ goals: [Goal]) -> [Goal] {
        goals.filter { $0.status == .pending }
    }

    static func completed(_ goals: [Goal]) -> [Goal] {
        goals.filter { $0.status == .completed }
    }

    /// True when no record has the same normalized name and the mapped unit.
    static func wouldCreateNewRecord(for goal: Goal, records: [RecordModel]) -> Bool {
        let goalName = normalizedName(goal.name)
        let recordUnit = recordUnit(for: goal.unit)

        return !records.contains {
            normalizedName($0.exercise) == goalName && $0.unit == recordUnit
        }
    }

    private static func normalizedName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func recordUnit(for unit: GoalUnit) -> RecordUnit {
        switch unit {
        case .reps: return .reps
        case .sec: return .sec
        case .min: return .min
        case .km: return .km
        }
    }
}
