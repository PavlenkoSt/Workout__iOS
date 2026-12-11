import SwiftUI
import SwiftData

/// Colour of one exercise "station" in the Street Park design.
enum StationColor: CaseIterable {
    case lime, orange, green, steel

    var fill: Color {
        switch self {
        case .lime: return ParkTheme.lime
        case .orange: return ParkTheme.orange
        // Slightly darker park green (#2A8654): white on #2F8F5B is only 4.04:1.
        case .green: return Color(hex: 0x2A8654)
        // Steel-dark (#4D5359): white text on plain steel (#8A9096) is below 4.5:1.
        case .steel: return Color(hex: 0x4D5359)
        }
    }

    var onFill: Color {
        switch self {
        case .lime, .orange: return ParkTheme.ink
        case .green, .steel: return .white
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
        for (keywords, picto) in rules where keywords.contains(where: { n.contains($0) }) {
            return picto
        }
        return type == .staticType ? .hold : .generic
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
}
