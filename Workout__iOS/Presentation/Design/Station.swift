import SwiftUI
import SwiftData

/// Colour of one exercise "station" in the Street Park design.
enum StationColor: CaseIterable {
    case lime, orange, green, steel

    var fill: Color {
        switch self {
        case .lime: return ParkTheme.lime
        case .orange: return ParkTheme.orange
        case .green: return ParkTheme.parkGreen
        // Steel-dark: white text on plain steel (#8A9096) is below 4.5:1.
        case .steel: return ParkTheme.steelDark
        }
    }

    var onFill: Color { hasDarkText ? ParkTheme.ink : .white }

    /// True when text on the fill is ink (lime, orange); false when it is white (green, steel).
    var hasDarkText: Bool {
        switch self {
        case .lime, .orange: return true
        case .green, .steel: return false
        }
    }
}

/// One simple icon for each exercise type (SF Symbols). The icon says how the exercise is
/// done (reps, ladder, hold, session), not which movement it is.
enum ExerciseIcon: CaseIterable {
    case reps, ladder, hold, warmup, flexibility, handBalance

    init(type: ExerciseType) {
        switch type {
        case .dynamic: self = .reps
        case .ladder: self = .ladder
        case .staticType: self = .hold
        case .warmup: self = .warmup
        case .flexibilitySession: self = .flexibility
        case .handBalanceSession: self = .handBalance
        }
    }

    init(card: WorkoutCard) {
        self.init(type: card.exercises.first?.type ?? .dynamic)
    }

    var systemName: String {
        switch self {
        case .reps: return "arrow.up.arrow.down"
        case .ladder: return "stairs"
        case .hold: return "timer"
        case .warmup: return "flame.fill"
        case .flexibility: return "arrow.left.and.right"
        case .handBalance: return "hand.raised.fill"
        }
    }
}

enum Stations {
    /// Session cards are steel. Other cards cycle lime, orange, green in card order.
    static func colors(for cards: [WorkoutCard]) -> [PersistentIdentifier: StationColor] {
        let cycle: [StationColor] = [.lime, .orange, .green]
        var result: [PersistentIdentifier: StationColor] = [:]
        var index = 0
        for card in cards {
            if card.kind == .session {
                result[card.id] = .steel
            } else {
                result[card.id] = cycle[index % cycle.count]
                index += 1
            }
        }
        return result
    }

    /// Cards of a day plan and their station colours. Home and the workout screen both call
    /// this, so a card has the same colour on both, whatever order the exercises arrive in.
    static func cardsWithColors(
        for exercises: [TrainingExercise]
    ) -> (cards: [WorkoutCard], colors: [PersistentIdentifier: StationColor]) {
        let cards = WorkoutCard.makeCards(from: exercises)
        return (cards, colors(for: cards))
    }
}
