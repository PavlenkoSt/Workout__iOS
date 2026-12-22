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

    /// The fill as "RRGGBB", for the rest Live Activity, which cannot use app colours.
    var hex: String {
        switch self {
        case .lime: return "C8F031"
        case .orange: return "FF6A2B"
        case .green: return "2A8654"
        case .steel: return "4D5359"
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

    /// A ladder card gets the ladder icon even when its rungs are stored as reps exercises.
    init(card: WorkoutCard) {
        if card.isLadder {
            self = .ladder
        } else {
            self.init(type: card.exercises.first?.type ?? .dynamic)
        }
    }

    enum Source: Equatable {
        /// An SF Symbol.
        case system(String)
        /// A template vector image in Assets.xcassets/ExerciseIcons.
        case asset(String)
    }

    /// Warm-up: SF Symbols. Flexibility: Material Symbols (Apache 2.0).
    /// Reps, hold, ladder, hand balance: Phosphor fill (MIT). Licences in Resources/Icons.
    var source: Source {
        switch self {
        case .warmup: return .system("figure.cooldown")
        case .flexibility: return .asset("exercise.flexibility")
        case .reps: return .asset("exercise.reps")
        case .hold: return .asset("exercise.hold")
        case .ladder: return .asset("exercise.ladder")
        case .handBalance: return .asset("exercise.handBalance")
        }
    }

    var image: Image {
        switch source {
        case .system(let name): return Image(systemName: name)
        case .asset(let name): return Image(name)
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

    /// Colours for a list of exercise types, in order: the same cycle as `colors(for:)`.
    /// Sessions (warm-up, flexibility, hand balance) are steel and do not advance the cycle.
    static func colors(forTypes types: [ExerciseType]) -> [StationColor] {
        let cycle: [StationColor] = [.lime, .orange, .green]
        var index = 0
        return types.map { type in
            switch type {
            case .warmup, .flexibilitySession, .handBalanceSession:
                return .steel
            case .dynamic, .ladder, .staticType:
                defer { index += 1 }
                return cycle[index % cycle.count]
            }
        }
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
