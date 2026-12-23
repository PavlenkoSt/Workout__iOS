import Foundation
import SwiftData

/// A screen behind the Plans tab. Task 5 builds the program and workout screens.
enum PlansRoute: Hashable {
    /// A catalog program, by `Program.id`.
    case program(String)
    /// A catalog ready workout, by `PlanWorkout.id`.
    case workout(String)
    /// One of the user's own workouts (a `Preset`).
    case myWorkout(PersistentIdentifier)
}

/// What the Plans tab lists and the text of its cards and rows.
enum PlansSections {
    /// Programs and ready workouts in catalog order, free ones first, then Pro ones.
    /// Locked items stay in the lists (they show a Pro chip), so the order is the same with Pro.
    static func make(isPro: Bool) -> (programs: [Program], workouts: [PlanWorkout]) {
        (
            programs: freeFirst(ProgramCatalog.programs, isFree: \.isFree),
            workouts: freeFirst(ProgramCatalog.workouts, isFree: \.isFree)
        )
    }

    /// A stable partition: free items keep their order, then Pro items keep theirs.
    static func freeFirst<T>(_ items: [T], isFree: KeyPath<T, Bool>) -> [T] {
        items.filter { $0[keyPath: isFree] } + items.filter { !$0[keyPath: isFree] }
    }

    static func isLocked(isFree: Bool, isPro: Bool) -> Bool {
        !isFree && !isPro
    }

    /// "Bar · Beginner"; more than one equipment: "Bar, Parallel bars · Intermediate".
    static func programLabel(_ program: Program) -> String {
        let equipment = program.equipment.map(\.title).joined(separator: ", ")
        return equipment.isEmpty ? program.level.title : "\(equipment) · \(program.level.title)"
    }

    /// "6 weeks · 3 days a week".
    static func programLength(_ program: Program) -> String {
        let weeks = program.weeks == 1 ? "1 week" : "\(program.weeks) weeks"
        let days = program.daysPerWeek == 1 ? "1 day a week" : "\(program.daysPerWeek) days a week"
        return "\(weeks) · \(days)"
    }

    /// "Pull-ups, dips, push-ups · 30 min": the first three exercise names, then the minutes.
    static func workoutLine(_ workout: PlanWorkout) -> String {
        let names = workoutNames(workout)
        let minutes = minutesText(workout)
        return names.isEmpty ? minutes : "\(names) · \(minutes)"
    }

    /// "Pull-ups, dips, push-ups": the first three exercise names.
    static func workoutNames(_ workout: PlanWorkout) -> String {
        workout.exercises.prefix(3).enumerated().map { index, exercise in
            index == 0 ? exercise.name : lowercasedFirst(exercise.name)
        }
        .joined(separator: ", ")
    }

    static func minutesText(_ workout: PlanWorkout) -> String {
        "\(workout.minutes) min"
    }

    /// The type icon of a ready workout row: the type of its first non-session exercise.
    static func icon(for workout: PlanWorkout) -> ExerciseIcon {
        let kinds = workout.exercises.map(\.kind)
        let main = kinds.first { if case .session = $0 { return false } else { return true } } ?? kinds.first
        switch main {
        case .reps: return .reps
        case .hold: return .hold
        case .ladder: return .ladder
        case .session(let type): return ExerciseIcon(type: type)
        case nil: return .reps
        }
    }

    /// Only the first letter goes lower case, so "L-sit" in "Tuck L-sit" stays as it is.
    private static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }
}
