import Foundation

struct StatisticsRow: Equatable {
    let title: String
    let done: Int
    let planned: Int
    /// "reps" or "sec".
    let unit: String
}

enum TrainingStatistics {
    /// One row per workout card (a ladder is one row); sessions excluded. unit "reps" or "sec".
    static func rows(for exercises: [TrainingExercise]) -> [StatisticsRow] {
        rows(for: WorkoutCard.makeCards(from: exercises)).map(\.row)
    }

    /// The cards that have a row, each with its row, in card order. Use this to show a row
    /// next to the card's colour and icon.
    static func rows(for cards: [WorkoutCard]) -> [(card: WorkoutCard, row: StatisticsRow)] {
        cards.compactMap { card in
            guard card.kind != .session else { return nil }
            let row = StatisticsRow(
                title: card.title,
                done: card.doneTotal,
                planned: card.plannedTotal,
                unit: card.kind == .seconds ? "sec" : "reps"
            )
            return (card, row)
        }
    }

    /// Sums only the rows counted in reps. Seconds do not add to reps.
    static func totals(for rows: [StatisticsRow]) -> (done: Int, planned: Int) {
        rows.filter { $0.unit == "reps" }
            .reduce((done: 0, planned: 0)) { ($0.done + $1.done, $0.planned + $1.planned) }
    }
}
