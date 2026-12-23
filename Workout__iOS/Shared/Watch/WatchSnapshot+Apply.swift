import Foundation

nonisolated extension WatchSnapshot {
    /// The snapshot as the phone will see it after `event`, so the watch can show it at once.
    /// An event the phone would skip changes nothing.
    func applying(_ event: WatchEvent) -> WatchSnapshot {
        var result = self
        switch event.kind {
        case let .logSet(exerciseID, stepIndex, value):
            result.log(exerciseID: exerciseID, stepIndex: stepIndex, value: value)
        case let .logHold(exerciseID, stepIndex, seconds):
            result.log(exerciseID: exerciseID, stepIndex: stepIndex, value: seconds)
        case let .undo(exerciseID, stepIndex):
            result.undo(exerciseID: exerciseID, stepIndex: stepIndex)
        case let .gtgLog(planID, value):
            for index in result.gtgPlans.indices where result.gtgPlans[index].id == planID {
                result.gtgPlans[index].todayTotal += value
                result.gtgPlans[index].setsToday += 1
            }
        case .workoutStarted, .workoutRecorded:
            break
        }
        return result
    }

    func day(for date: Date, calendar: Calendar = .current) -> WatchDay? {
        let key = DayKey.string(for: date, calendar: calendar)
        return days.first { $0.dayKey == key }
    }

    /// Logs only the next undone step, so a set logged on both devices counts once.
    private mutating func log(exerciseID: String, stepIndex: Int, value: Int) {
        let next = steps(of: exerciseID).filter { !$0.isDone }.map(\.stepIndex).min()
        guard stepIndex == next else { return }
        updateStep(exerciseID: exerciseID, stepIndex: stepIndex) {
            $0.isDone = true
            $0.loggedValue = value
        }
    }

    private mutating func undo(exerciseID: String, stepIndex: Int) {
        let last = steps(of: exerciseID).filter(\.isDone).map(\.stepIndex).max()
        guard stepIndex == last else { return }
        updateStep(exerciseID: exerciseID, stepIndex: stepIndex) {
            $0.isDone = false
            $0.loggedValue = nil
        }
    }

    private func steps(of exerciseID: String) -> [WatchStep] {
        days.flatMap(\.cards).flatMap(\.steps).filter { $0.exerciseID == exerciseID }
    }

    private mutating func updateStep(exerciseID: String, stepIndex: Int, _ update: (inout WatchStep) -> Void) {
        for day in days.indices {
            for card in days[day].cards.indices {
                for step in days[day].cards[card].steps.indices {
                    let candidate = days[day].cards[card].steps[step]
                    if candidate.exerciseID == exerciseID && candidate.stepIndex == stepIndex {
                        update(&days[day].cards[card].steps[step])
                    }
                }
            }
        }
    }
}
