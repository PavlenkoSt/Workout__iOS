import Foundation
import SwiftData

/// One row of a preset's exercise list: a single exercise, or all rungs of a saved ladder.
/// Pure grouping and text, no view code. Mirrors `WorkoutCard` for the Home day plan.
struct PresetRow: Identifiable {
    /// The exercises of the row in order. Never empty; more than one only for a ladder.
    let exercises: [PresetExercise]

    var id: PersistentIdentifier { exercises[0].persistentModelID }
    var first: PresetExercise { exercises[0] }
    var isLadder: Bool { first.ladderGroupID != nil }

    var icon: ExerciseIcon { isLadder ? .ladder : ExerciseIcon(type: first.type) }

    /// Second line of the row: "Ladder 1 → 5", "3 × 10 · rest 90 s", "3 × 45 s", "Session".
    var structureLine: String {
        if isLadder, let last = exercises.last {
            return "Ladder \(first.reps) → \(last.reps)"
        }
        switch first.type {
        case .warmup, .flexibilitySession, .handBalanceSession:
            return "Session"
        case .staticType:
            return "\(first.sets) × \(first.reps) s"
        case .dynamic, .ladder:
            let shape = "\(first.sets) × \(first.reps)"
            return first.rest > 0 ? "\(shape) · rest \(first.rest) s" : shape
        }
    }

    /// Rows in `order`: consecutive exercises with the same non-nil `ladderGroupID` make one row.
    static func makeRows(from exercises: [PresetExercise]) -> [PresetRow] {
        var groups: [[PresetExercise]] = []
        for exercise in exercises.sorted(by: { $0.order < $1.order }) {
            if let groupID = exercise.ladderGroupID,
               let lastGroup = groups.last,
               lastGroup.last?.ladderGroupID == groupID {
                groups[groups.count - 1].append(exercise)
            } else {
                groups.append([exercise])
            }
        }
        return groups.map { PresetRow(exercises: $0) }
    }

    /// One station colour per row, the same cycle as Home cards: sessions steel, the others
    /// lime, orange, green. A ladder is one row, so it takes one colour.
    static func colors(for rows: [PresetRow]) -> [StationColor] {
        Stations.colors(forTypes: rows.map(\.first.type))
    }

    /// Moves whole rows and gives every exercise its new `order` (0, 1, 2, ...).
    /// Returns all exercises in the new order.
    @discardableResult
    static func move(
        _ rows: [PresetRow], fromOffsets source: IndexSet, toOffset destination: Int
    ) -> [PresetExercise] {
        // Same result as SwiftUI's `move(fromOffsets:toOffset:)`, without a SwiftUI import.
        let picked = source.sorted().map { rows[$0] }
        var moved = rows.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertAt = destination - source.filter { $0 < destination }.count
        moved.insert(contentsOf: picked, at: min(max(insertAt, 0), moved.count))
        let exercises = moved.flatMap(\.exercises)
        for (index, exercise) in exercises.enumerated() where exercise.order != index {
            exercise.order = index
        }
        return exercises
    }

    /// "1 exercise", "4 exercises". A ladder counts as one exercise, as on Home.
    static func exerciseCountText(for exercises: [PresetExercise]) -> String {
        let count = makeRows(from: exercises).count
        return "\(count) \(count == 1 ? "exercise" : "exercises")"
    }
}
