import Foundation

/// "Last time" and "Best" summaries for one workout card, built from earlier training days.
struct ExerciseHistory: Equatable {
    let lastTime: String?
    let best: String?

    static let empty = ExerciseHistory(lastTime: nil, best: nil)

    /// `pastDays` must be sorted newest first.
    static func make(for card: WorkoutCard, pastDays: [TrainingDay]) -> ExerciseHistory {
        make(for: card, pastCards: pastDays.map { WorkoutCard.makeCards(from: $0.exercises) })
    }

    /// `pastCards` holds the cards of each past day, newest day first.
    static func make(for card: WorkoutCard, pastCards: [[WorkoutCard]]) -> ExerciseHistory {
        guard card.kind != .session else { return .empty }
        func matches(_ c: WorkoutCard) -> Bool { isSameExercise(c, card) }
        return card.isLadder
            ? ladderHistory(pastCards, matches, \.ladderResult)
            : plainHistory(pastCards, matches, isSeconds: card.kind == .seconds)
    }

    /// The rule that ties a past card to today's card.
    static func isSameExercise(_ a: WorkoutCard, _ b: WorkoutCard) -> Bool {
        a.kind == b.kind && a.isLadder == b.isLadder && normalizedName(a.title) == normalizedName(b.title)
    }

    static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func ladderHistory(
        _ days: [[WorkoutCard]], _ matches: (WorkoutCard) -> Bool,
        _ result: (WorkoutCard) -> (first: Int, last: Int)?
    ) -> ExerciseHistory {
        // One result per past day (first matching card with data), newest first.
        let results = days.compactMap { $0.lazy.filter(matches).compactMap(result).first }
        guard let newest = results.first else { return .empty }
        var top = newest
        for r in results.dropFirst() where r.last > top.last { top = r }
        return ExerciseHistory(lastTime: label(newest), best: label(top))
    }

    private static func label(_ r: (first: Int, last: Int)) -> String {
        "Ladder \(r.first) → \(r.last)"
    }

    private static func plainHistory(
        _ days: [[WorkoutCard]], _ matches: (WorkoutCard) -> Bool, isSeconds: Bool
    ) -> ExerciseHistory {
        let results = days.compactMap { $0.lazy.filter(matches).compactMap(\.plainValues).first }
        guard let newest = results.first else { return .empty }
        let last = newest.map(String.init).joined(separator: " · ") + (isSeconds ? " sec" : "")
        let bestValue = results.flatMap { $0 }.max() ?? 0
        return ExerciseHistory(lastTime: last, best: "\(bestValue) " + (isSeconds ? "sec" : "reps"))
    }
}

private extension WorkoutCard {
    /// (first rung reps, last done rung reps) of the leading run of done rungs; nil when none done.
    var ladderResult: (first: Int, last: Int)? {
        let rungs = exercises.sorted { $0.order < $1.order }
        let done = rungs.prefix { $0.setsDone >= $0.sets }
        guard let first = rungs.first, let last = done.last else { return nil }
        return (first.reps, last.reps)
    }

    /// Logged values in set order, legacy sets at planned reps; nil when no set was done.
    var plainValues: [Int]? {
        guard let ex = exercises.first, ex.setsDone > 0 else { return nil }
        let logged = ex.setLogs.sorted { $0.index < $1.index }.map(\.value)
        return logged + Array(repeating: ex.reps, count: max(ex.setsDone - logged.count, 0))
    }
}
