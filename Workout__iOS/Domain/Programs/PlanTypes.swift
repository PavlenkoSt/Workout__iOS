import Foundation

enum PlanEquipment: String, CaseIterable {
    case bar, parallelBars, floor, wall

    var title: String {
        switch self {
        case .bar: "Bar"
        case .parallelBars: "Parallel bars"
        case .floor: "Floor"
        case .wall: "Wall"
        }
    }
}

enum PlanLevel: String {
    case beginner, intermediate

    var title: String {
        switch self {
        case .beginner: "Beginner"
        case .intermediate: "Intermediate"
        }
    }
}

/// One exercise of a catalog entry, before it becomes `TrainingExercise` rows.
struct PlanExercise: Equatable {
    let name: String
    let kind: Kind

    enum Kind: Equatable {
        case reps(sets: Int, reps: Int, rest: Int)
        case hold(sets: Int, seconds: Int, rest: Int)
        /// `count` ladder groups, each with rungs `from`…`to`.
        case ladder(from: Int, to: Int, rest: Int, count: Int)
        case session(ExerciseType)
    }

    static func reps(_ name: String, _ sets: Int, _ reps: Int, rest: Int) -> PlanExercise {
        PlanExercise(name: name, kind: .reps(sets: sets, reps: reps, rest: rest))
    }

    static func hold(_ name: String, _ sets: Int, _ seconds: Int, rest: Int) -> PlanExercise {
        PlanExercise(name: name, kind: .hold(sets: sets, seconds: seconds, rest: rest))
    }

    static func ladder(_ name: String, from: Int, to: Int, rest: Int, count: Int = 1) -> PlanExercise {
        PlanExercise(name: name, kind: .ladder(from: from, to: to, rest: rest, count: count))
    }

    static func session(_ name: String, _ type: ExerciseType) -> PlanExercise {
        PlanExercise(name: name, kind: .session(type))
    }
}

struct PlanWeekBlock: Equatable {
    let weeks: ClosedRange<Int>
    let exercises: [PlanExercise]

    var title: String {
        weeks.lowerBound == weeks.upperBound
            ? "Week \(weeks.lowerBound)"
            : "Week \(weeks.lowerBound)–\(weeks.upperBound)"
    }
}

struct Program: Identifiable, Equatable {
    let id: String
    let name: String
    let summary: String
    let equipment: [PlanEquipment]
    let level: PlanLevel
    let weeks: Int
    let daysPerWeek: Int
    let isFree: Bool
    let blocks: [PlanWeekBlock]

    var sessionCount: Int { weeks * daysPerWeek }

    /// The 1-based week of the 0-based session `index`.
    func week(ofSession index: Int) -> Int {
        index / daysPerWeek + 1
    }

    func exercises(forSession index: Int) -> [PlanExercise] {
        let week = week(ofSession: index)
        return blocks.first { $0.weeks.contains(week) }?.exercises ?? []
    }
}

/// A ready one-day workout. The warm-up is not listed; `PlanExpander` adds it.
struct PlanWorkout: Identifiable, Equatable {
    let id: String
    let name: String
    let summary: String
    let equipment: [PlanEquipment]
    let minutes: Int
    let isFree: Bool
    let exercises: [PlanExercise]
}
