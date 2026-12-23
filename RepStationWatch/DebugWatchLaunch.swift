#if DEBUG
import Foundation

/// Debug-only launch options for screenshots without a phone. With either option the store
/// keeps the snapshot in memory and does not activate `WCSession`.
///
/// - `-watchSample pro`: a Pro snapshot with today's workout (with a hold) and two GtG plans.
/// - `-watchSample empty`: a Pro snapshot with no workout today.
/// - `-watchSample free`: a snapshot of a user without Pro.
/// - `-watchNoSnapshot`: no snapshot, as before the phone sends one.
/// - `-watchSampleReplay <seconds>` (with `-watchSample`): after that delay the store gets the sample
///   again as an older phone snapshot, to check that the watch's own logged sets stay done.
enum DebugWatchLaunch {
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static var noSnapshot: Bool { arguments.contains("-watchNoSnapshot") }

    static var replaySampleAfter: Double? {
        guard let index = arguments.firstIndex(of: "-watchSampleReplay"), arguments.indices.contains(index + 1) else {
            return nil
        }
        return Double(arguments[index + 1])
    }

    static var sample: WatchSnapshot? {
        guard let index = arguments.firstIndex(of: "-watchSample"), arguments.indices.contains(index + 1) else {
            return nil
        }
        switch arguments[index + 1] {
        case "pro": return sampleSnapshot(isPro: true, withWorkout: true)
        case "empty": return sampleSnapshot(isPro: true, withWorkout: false)
        case "free": return sampleSnapshot(isPro: false, withWorkout: true)
        default: return nil
        }
    }

    private static func sampleSnapshot(isPro: Bool, withWorkout: Bool, now: Date = Date()) -> WatchSnapshot {
        let today = Calendar.current.startOfDay(for: now)
        let cards = withWorkout ? [
            card("pullups", "Pull-ups", targets: [5, 5, 5], done: 2),
            card("dips", "Dips", targets: [8, 8, 8], done: 0),
            card("ladder", "Push-up ladder", targets: [1, 2, 3, 4, 5], done: 0, isLadder: true),
            card("plank", "Plank", targets: [20, 20], done: 0, kind: .seconds),
        ] : []
        return WatchSnapshot(
            isPro: isPro,
            generatedAt: now,
            days: [WatchDay(dayKey: DayKey.string(for: today), date: today, cards: cards)],
            gtgPlans: [
                WatchGtgPlan(id: UUID().uuidString, name: "Pull-ups", unitLabel: "reps", perSet: 3,
                             todayTotal: 12, goal: 24, setsToday: 4, setsGoal: 8),
                WatchGtgPlan(id: UUID().uuidString, name: "Dead hang", unitLabel: "sec", perSet: 30,
                             todayTotal: 30, goal: 180, setsToday: 1, setsGoal: 6),
            ]
        )
    }

    private static func card(_ id: String, _ title: String, targets: [Int], done: Int,
                             isLadder: Bool = false, kind: WatchCardKind = .reps) -> WatchCard {
        WatchCard(
            id: id, title: title, kind: kind, isLadder: isLadder, restSeconds: 90,
            steps: targets.enumerated().map { index, target in
                WatchStep(exerciseID: id, stepIndex: index, target: target, isDone: index < done,
                          loggedValue: index < done ? target : nil)
            }
        )
    }
}
#endif
