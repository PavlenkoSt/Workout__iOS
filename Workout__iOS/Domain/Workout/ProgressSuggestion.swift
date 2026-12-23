import Foundation

/// The next step up for one workout card, offered after two clean sessions of the same plan.
enum ProgressSuggestion: Equatable {
    /// `to` is the new last rung.
    case ladder(from: Int, to: Int, step: Int)
    case reps(Int)
    case hold(seconds: Int)

    var chipText: String { "Try \(accessibilityValue)" }

    var accessibilityValue: String {
        switch self {
        case let .ladder(from, to, _): return "\(from)→\(to)"
        case let .reps(reps): return "\(reps) reps"
        case let .hold(seconds): return "\(seconds) s"
        }
    }

    /// For VoiceOver: "1 to 6" (it reads "→" as "right arrow"), "11 reps", "35 s".
    var spokenValue: String {
        if case let .ladder(from, to, _) = self { return "\(from) to \(to)" }
        return accessibilityValue
    }

    /// `pastCards` holds the cards of each past day, newest day first. The caller decides whether
    /// the shown card is still open for a suggestion (today, nothing done yet).
    static func make(for card: WorkoutCard, pastCards: [[WorkoutCard]]) -> ProgressSuggestion? {
        guard card.kind != .session else { return nil }
        // The last two sessions: one per day, the first matching card of that day.
        let sessions = Array(pastCards.lazy
            .compactMap { day in day.first { ExerciseHistory.isSameExercise($0, card) } }
            .prefix(2))
        guard sessions.count == 2,
              sessions.allSatisfy({ $0.isClean && $0.hasSamePlan(as: card) }),
              let first = card.exercises.first, let last = card.exercises.last else { return nil }

        if card.isLadder {
            let rungs = card.exercises.map(\.reps)
            // "One step up" is only defined for an ascending ladder.
            guard zip(rungs, rungs.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
            let step = rungs.count > 1 ? rungs[1] - rungs[0] : 1
            return .ladder(from: first.reps, to: last.reps + step, step: step)
        }
        return card.kind == .seconds ? .hold(seconds: first.reps + 5) : .reps(first.reps + 1)
    }
}

private extension WorkoutCard {
    /// Every step done, and no logged hold shorter than planned. A set counted without a log
    /// (legacy counter) is done at its planned value.
    var isClean: Bool {
        guard steps.allSatisfy(\.isDone) else { return false }
        guard kind == .seconds else { return true }
        return exercises.allSatisfy { ex in ex.setLogs.allSatisfy { $0.value >= ex.reps } }
    }

    /// Ladders compare the rung list; reps and holds compare sets and reps.
    func hasSamePlan(as other: WorkoutCard) -> Bool {
        if isLadder { return exercises.map(\.reps) == other.exercises.map(\.reps) }
        return exercises.map(\.sets) == other.exercises.map(\.sets)
            && exercises.map(\.reps) == other.exercises.map(\.reps)
    }
}
