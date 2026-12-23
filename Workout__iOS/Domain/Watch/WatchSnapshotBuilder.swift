import Foundation
import os
import SwiftData

/// Builds what the phone sends to the watch from the stored days and GtG plans.
struct WatchSnapshotBuilder {
    static let dayCount = 7

    private static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    /// `days` may hold any range: only today through today + 6 go in, one day per date
    /// (the day Home shows), sorted by date. Only active plans go in. `appliedEventIDs` tells the
    /// watch which of its events the phone has applied.
    static func make(days: [TrainingDay], gtgPlans: [GtgPlan], isPro: Bool, now: Date,
                     calendar: Calendar = .current, appliedEventIDs: [UUID] = []) -> WatchSnapshot {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: dayCount, to: today) ?? today
        let inRange = days.filter { !$0.isDeleted && $0.date >= today && $0.date < end }
        let byKey = Dictionary(grouping: inRange) { HealthWorkoutPlanner.dayKey(for: $0.date, calendar: calendar) }
        let watchDays = byKey.compactMap { key, sameDate -> WatchDay? in
            guard let day = TrainingDay.displayDay(among: sameDate) else { return nil }
            let cards = WorkoutCard.makeCards(from: day.exercises.filter { !$0.isDeleted }).compactMap(card)
            return WatchDay(dayKey: key, date: day.date, cards: cards)
        }
        .sorted { $0.date < $1.date }

        let plans = gtgPlans
            .filter { !$0.isDeleted && $0.isActive }
            .sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
            .map { plan in
                let today = GtgProgress.setsToday(plan, now: now, calendar: calendar)
                return WatchGtgPlan(
                    id: plan.id.uuidString,
                    name: plan.name,
                    unitLabel: plan.unit == .sec ? "s" : "reps",
                    perSet: plan.perSet,
                    todayTotal: today.reduce(0) { $0 + $1.value },
                    goal: plan.perSet * plan.setsGoal,
                    setsToday: today.count,
                    setsGoal: plan.setsGoal
                )
            }

        return WatchSnapshot(isPro: isPro, generatedAt: now, days: watchDays, gtgPlans: plans,
                             appliedEventIDs: appliedEventIDs)
    }

    /// nil when an id cannot be encoded, or is still temporary (a row not saved yet): the card is left
    /// out. A temporary id changes at the save, so a watch event with it would never find its row;
    /// the save sends a new snapshot with the card.
    private static func card(_ card: WorkoutCard) -> WatchCard? {
        guard !WatchIDs.isTemporary(card.id),
              !card.exercises.contains(where: { WatchIDs.isTemporary($0.persistentModelID) }) else {
            logger.info("Left out watch card \(card.title, privacy: .public) until it is saved")
            return nil
        }
        guard let id = WatchIDs.string(for: card.id) else {
            logger.error("Left out watch card \(card.title, privacy: .public): no id")
            return nil
        }
        var steps: [WatchStep] = []
        for exercise in card.exercises {
            guard let exerciseID = WatchIDs.string(for: exercise.persistentModelID) else {
                logger.error("Left out watch card \(card.title, privacy: .public): no exercise id")
                return nil
            }
            let target = card.kind == .session ? 1 : exercise.reps
            let values = Dictionary(exercise.setLogs.map { ($0.index, $0.value) }, uniquingKeysWith: { first, _ in first })
            for index in 0..<max(exercise.sets, 0) {
                let isDone = index < exercise.setsDone
                steps.append(WatchStep(exerciseID: exerciseID, stepIndex: index, target: target,
                                       isDone: isDone, loggedValue: isDone ? values[index] : nil))
            }
        }
        return WatchCard(id: id, title: card.title, kind: kind(card.kind), isLadder: card.isLadder,
                         restSeconds: card.restSeconds, steps: steps)
    }

    private static func kind(_ kind: WorkoutCardKind) -> WatchCardKind {
        switch kind {
        case .reps: return .reps
        case .seconds: return .seconds
        case .session: return .session
        }
    }
}
