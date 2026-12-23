import Foundation
import SwiftData

/// A planned exercise row: a day's `TrainingExercise` or a preset's `PresetExercise`.
/// Home cards, preset rows and the sync merge all order and group rows with the helpers below,
/// so they agree even when a sync merge leaves two rows on one `order`.
nonisolated protocol PlanRow: AnyObject {
    var order: Int { get }
    var name: String { get }
    var type: ExerciseType { get }
    var sets: Int { get }
    var reps: Int { get }
    var rest: Int { get }
    var ladderGroupID: UUID? { get }
    var persistentModelID: PersistentIdentifier { get }
}

extension TrainingExercise: PlanRow {}
extension PresetExercise: PlanRow {}

nonisolated enum PlanOrdering {
    /// The content of a row as text. Also the sync merge's content key, so keep the format.
    static func signature(_ row: some PlanRow) -> String {
        "\(row.name)|\(row.type.rawValue)|\(row.sets)|\(row.reps)|\(row.rest)|\(row.order)"
    }

    /// By `order`; equal orders fall back to content, then to the identifier, so the result
    /// never depends on fetch order.
    static func precedes<Row: PlanRow>(_ a: Row, _ b: Row) -> Bool {
        if a.order != b.order { return a.order < b.order }
        let sa = signature(a), sb = signature(b)
        if sa != sb { return sa < sb }
        return a.persistentModelID < b.persistentModelID
    }

    /// Rows in plan order, one group per card: all rungs of one ladder (`ladderGroupID`) join
    /// the group at the place of the first rung, even when another row sits between them.
    static func ladderGroups<Row: PlanRow>(_ rows: [Row]) -> [[Row]] {
        var groups: [[Row]] = []
        var groupIndex: [UUID: Int] = [:]
        for row in rows.sorted(by: precedes) {
            if let gid = row.ladderGroupID {
                if let index = groupIndex[gid] {
                    groups[index].append(row)
                    continue
                }
                groupIndex[gid] = groups.count
            }
            groups.append([row])
        }
        return groups
    }
}
