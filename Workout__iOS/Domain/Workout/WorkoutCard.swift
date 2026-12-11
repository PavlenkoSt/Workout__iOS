import Foundation
import SwiftData

enum WorkoutCardKind: Equatable { case reps, seconds, session }

struct WorkoutStep: Equatable {
    let exercise: TrainingExercise
    let target: Int
    let isDone: Bool

    static func == (lhs: WorkoutStep, rhs: WorkoutStep) -> Bool {
        lhs.exercise.persistentModelID == rhs.exercise.persistentModelID
            && lhs.target == rhs.target
            && lhs.isDone == rhs.isDone
    }
}

struct WorkoutCard: Identifiable, Equatable {
    let id: PersistentIdentifier
    let title: String
    let kind: WorkoutCardKind
    let isLadder: Bool
    let exercises: [TrainingExercise]

    var steps: [WorkoutStep] {
        exercises.flatMap { ex -> [WorkoutStep] in
            let target = kind == .session ? 1 : ex.reps
            return (0..<max(ex.sets, 0)).map { i in
                WorkoutStep(exercise: ex, target: target, isDone: i < ex.setsDone)
            }
        }
    }

    var currentStep: WorkoutStep? { steps.first { !$0.isDone } }

    var isComplete: Bool { exercises.allSatisfy { $0.setsDone >= $0.sets } }

    var doneTotal: Int {
        exercises.reduce(0) { total, ex in
            let logged = ex.setLogs.reduce(0) { $0 + $1.value }
            let legacy = max(ex.setsDone - ex.setLogs.count, 0)
            return total + logged + legacy * ex.reps
        }
    }

    var plannedTotal: Int { exercises.reduce(0) { $0 + $1.sets * $1.reps } }

    var restSeconds: Int {
        guard kind != .session else { return 0 }
        return (currentStep?.exercise ?? exercises.last)?.rest ?? 0
    }

    var summary: String {
        guard let first = exercises.first, let last = exercises.last else { return "" }
        if isLadder { return "Ladder \(first.reps) → \(last.reps)" }
        if kind == .session { return "" }
        return "\(first.sets) × \(first.reps)"
    }

    static func == (lhs: WorkoutCard, rhs: WorkoutCard) -> Bool {
        lhs.id == rhs.id
            && lhs.exercises.map(\.persistentModelID) == rhs.exercises.map(\.persistentModelID)
    }

    static func kind(for type: ExerciseType) -> WorkoutCardKind {
        switch type {
        case .dynamic, .ladder: return .reps
        case .staticType: return .seconds
        case .warmup, .flexibilitySession, .handBalanceSession: return .session
        }
    }

    static func makeCards(from exercises: [TrainingExercise]) -> [WorkoutCard] {
        let sorted = exercises.sorted { $0.order < $1.order }
        var groups: [[TrainingExercise]] = []
        for ex in sorted {
            if let gid = ex.ladderGroupID,
               let lastGroup = groups.last,
               lastGroup.last?.ladderGroupID == gid {
                groups[groups.count - 1].append(ex)
            } else {
                groups.append([ex])
            }
        }
        return groups.map { group in
            let first = group[0]
            return WorkoutCard(
                id: first.persistentModelID,
                title: getExerciseName(exercise: first),
                kind: kind(for: first.type),
                isLadder: first.ladderGroupID != nil,
                exercises: group
            )
        }
    }
}
