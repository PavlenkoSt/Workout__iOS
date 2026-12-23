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

/// Text of catalog exercises on the program and ready-workout screens, in the Home row style.
enum PlanExerciseText {
    /// One row of a ready workout or of an open week block. A ladder is one row for all its rungs.
    struct Row: Identifiable, Equatable {
        let id: Int
        let title: String
        let line: String
        let station: StationColor
        let icon: ExerciseIcon
    }

    /// The second line of a row, as on Home: "4 × 15 · rest 60 s", "3 × 20 s · rest 60 s",
    /// "Ladder 1 → 5" (no progress yet), "3 × ladder 1 → 3", "Session".
    static func structureLine(_ exercise: PlanExercise) -> String {
        switch exercise.kind {
        case let .reps(sets, reps, rest):
            return withRest("\(sets) × \(reps)", rest)
        case let .hold(sets, seconds, rest):
            return withRest("\(sets) × \(seconds) s", rest)
        case let .ladder(from, to, _, count):
            return count > 1 ? "\(count) × ladder \(from) → \(to)" : "Ladder \(from) → \(to)"
        case .session:
            return "Session"
        }
    }

    /// One line for a week block: "Dead hang 3 × 20 s, Negative pull-ups 3 × 3, …".
    /// A session shows only its name.
    static func summary(_ exercises: [PlanExercise]) -> String {
        exercises.map(shortForm).joined(separator: ", ")
    }

    /// "Dead hang 3 × 20 s", "Pull-ups ladder 1 → 2", "Pull-ups 3 × ladder 1 → 3", "Wrist prep".
    static func shortForm(_ exercise: PlanExercise) -> String {
        switch exercise.kind {
        case let .reps(sets, reps, _):
            return "\(exercise.name) \(sets) × \(reps)"
        case let .hold(sets, seconds, _):
            return "\(exercise.name) \(sets) × \(seconds) s"
        case let .ladder(from, to, _, count):
            let ladder = "ladder \(from) → \(to)"
            return count > 1 ? "\(exercise.name) \(count) × \(ladder)" : "\(exercise.name) \(ladder)"
        case .session:
            return exercise.name
        }
    }

    /// Rows with the Home station colours (sessions steel, others lime, orange, green in turn).
    /// `includeWarmup` puts the warm-up first, as `PlanExpander` does on an empty day.
    static func rows(for exercises: [PlanExercise], includeWarmup: Bool) -> [Row] {
        let warmup = PlanExercise.session("Warm-up", .warmup)
        let all = (includeWarmup ? [warmup] : []) + exercises
        let types = all.map(type(of:))
        let stations = Stations.colors(forTypes: types)
        return all.enumerated().map { index, exercise in
            Row(id: index, title: exercise.name, line: structureLine(exercise),
                station: stations[index], icon: icon(of: exercise))
        }
    }

    private static func withRest(_ shape: String, _ rest: Int) -> String {
        rest > 0 ? "\(shape) · rest \(rest) s" : shape
    }

    private static func type(of exercise: PlanExercise) -> ExerciseType {
        switch exercise.kind {
        case .reps: return .dynamic
        case .hold: return .staticType
        case .ladder: return .ladder
        case .session(let type): return type
        }
    }

    private static func icon(of exercise: PlanExercise) -> ExerciseIcon {
        if case .ladder = exercise.kind { return .ladder }
        return ExerciseIcon(type: type(of: exercise))
    }
}
