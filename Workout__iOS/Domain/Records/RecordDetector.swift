import Foundation

enum RecordOutcome: Equatable {
    /// Not above the best.
    case none
    /// Nothing to compare with: the first logged value for this name and unit.
    case first
    case newRecord(previousBest: Int)
}

enum RecordDetector {
    /// best = max over earlier set values and the stored record for the same normalized name + unit
    static func check(value: Int, earlierValues: [Int], storedRecord: Int?) -> RecordOutcome {
        guard let best = [earlierValues.max(), storedRecord].compactMap({ $0 }).max() else {
            return .first
        }
        return value > best ? .newRecord(previousBest: best) : .none
    }

    static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// A new best made in the workout. `saved` is false when the free record limit blocked the row.
struct RecordEvent: Equatable {
    let exercise: String
    let value: Int
    let unit: RecordUnit
    let saved: Bool
}
