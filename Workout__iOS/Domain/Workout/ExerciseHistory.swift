import Foundation

/// "Last time" and "Best" summaries for one workout card, built from earlier training days.
struct ExerciseHistory: Equatable {
    let lastTime: String?
    let best: String?

    static let empty = ExerciseHistory(lastTime: nil, best: nil)

    /// `pastDays` must be sorted newest first.
    static func make(for card: WorkoutCard, pastDays: [TrainingDay]) -> ExerciseHistory {
        guard card.kind != .session else { return .empty }
        let key = normalized(card.title)
        let matches: [WorkoutCard] = pastDays.compactMap { day in
            WorkoutCard.makeCards(from: day.exercises).first {
                $0.kind != .session && $0.isLadder == card.isLadder && normalized($0.title) == key
            }
        }
        return card.isLadder
            ? ladderHistory(matches)
            : plainHistory(matches, unit: card.kind == .seconds ? "sec" : "reps")
    }

    private static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func ladderHistory(_ cards: [WorkoutCard]) -> ExerciseHistory {
        // (first rung reps, last done rung reps), newest first.
        let results: [(first: Int, last: Int)] = cards.compactMap { c in
            let rungs = c.exercises.sorted { $0.order < $1.order }
            let done = rungs.prefix { $0.setsDone >= $0.sets }
            guard let first = rungs.first, let last = done.last else { return nil }
            return (first.reps, last.reps)
        }
        guard let newest = results.first else { return .empty }
        var top = newest
        for r in results.dropFirst() where r.last > top.last { top = r }
        return ExerciseHistory(lastTime: label(newest), best: label(top))
    }

    private static func label(_ r: (first: Int, last: Int)) -> String {
        "Ladder \(r.first) → \(r.last)"
    }

    private static func plainHistory(_ cards: [WorkoutCard], unit: String) -> ExerciseHistory {
        let results: [[Int]] = cards.compactMap { c in
            guard let ex = c.exercises.first, ex.setsDone > 0 else { return nil }
            let logged = ex.setLogs.sorted { $0.index < $1.index }.map(\.value)
            let legacy = Array(repeating: ex.reps, count: max(ex.setsDone - logged.count, 0))
            return logged + legacy
        }
        guard let newest = results.first else { return .empty }
        let suffix = unit == "sec" ? " sec" : ""
        let last = newest.map(String.init).joined(separator: " · ") + suffix
        let bestValue = results.flatMap { $0 }.max() ?? 0
        return ExerciseHistory(lastTime: last, best: "\(bestValue) \(unit)")
    }
}
