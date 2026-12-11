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

/// Authored pictogram set. Asset names follow `pictogram.<rawValue>`.
enum Pictogram: String, CaseIterable {
    case pullUp, dip, pushUp, squat, handstand, hold, stretch, warmup, generic

    var assetName: String { "pictogram.\(rawValue)" }

    static func forExercise(name: String, type: ExerciseType) -> Pictogram {
        switch type {
        case .warmup: return .warmup
        case .flexibilitySession: return .stretch
        case .handBalanceSession: return .handstand
        default: break
        }
        let n = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let rules: [([String], Pictogram)] = [
            (["pull", "chin"], .pullUp),
            (["dip"], .dip),
            (["push", "press-up"], .pushUp),
            (["squat", "pistol", "lunge"], .squat),
            (["handstand", "hand balance"], .handstand),
            (["plank", "hold", "l-sit", "hang"], .hold),
            (["stretch", "mobility"], .stretch)
        ]
        for (keywords, picto) in rules where keywords.contains(where: { matchesAtWordStart(n, $0) }) {
            return picto
        }
        return type == .staticType ? .hold : .generic
    }

    /// True when `keyword` occurs in `text` right after a non-alphanumeric character or at the start.
    private static func matchesAtWordStart(_ text: String, _ keyword: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: keyword, range: searchStart..<text.endIndex) {
            if range.lowerBound == text.startIndex {
                return true
            }
            let previous = text[text.index(before: range.lowerBound)]
            if !(previous.isLetter || previous.isNumber) {
                return true
            }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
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
