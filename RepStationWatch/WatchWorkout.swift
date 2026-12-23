import Foundation
import Observation
import WatchKit

/// One workout on the watch: the screen state that a new phone snapshot must not reset
/// (the current page, the rest, the hold) and the counts for the Finished screen.
/// The cards themselves always come from the store's snapshot.
@MainActor
@Observable
final class WatchWorkout {
    struct Rest: Equatable {
        var cardID: String
        var startedAt: Date
        var endsAt: Date
    }

    struct Hold: Equatable {
        var cardID: String
        var target: Int
        var timer: HoldTimer
    }

    struct Summary: Equatable {
        var sets: Int
        var duration: TimeInterval
    }

    let dayKey: String
    let startedAt: Date

    /// The card on screen. nil shows the first page.
    var currentCardID: String?
    private(set) var rest: Rest?
    private(set) var hold: Hold?
    /// Set by "End workout".
    private(set) var summary: Summary?

    @ObservationIgnored private let store: WatchStore
    @ObservationIgnored private let haptics: (WKHapticType) -> Void
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var holdTask: Task<Void, Never>?
    /// Steps logged in this workout ("exerciseID#stepIndex"), for the set count. An undo takes one out.
    @ObservationIgnored private var loggedSteps: [String] = []

    init(day: WatchDay, store: WatchStore, now: Date = Date(),
         haptics: @escaping (WKHapticType) -> Void = { WKInterfaceDevice.current().play($0) }) {
        self.dayKey = day.dayKey
        self.startedAt = now
        self.store = store
        self.haptics = haptics
        self.currentCardID = Self.firstOpenCard(in: day.cards, after: nil)?.id ?? day.cards.first?.id
    }

    /// Today's day of this workout in the store's snapshot. nil when a new snapshot has no such day.
    var day: WatchDay? {
        store.snapshot?.days.first { $0.dayKey == dayKey }
    }

    var setsLogged: Int { loggedSteps.count }

    // MARK: Sets

    /// Logs the next step of `card` with `value`, then starts the rest (or moves on when the card is done).
    func log(_ card: WatchCard, value: Int, now: Date = Date()) {
        guard let step = card.nextStep else { return }
        if card.kind == .seconds {
            store.logHold(exerciseID: step.exerciseID, stepIndex: step.stepIndex, seconds: value)
        } else {
            store.logSet(exerciseID: step.exerciseID, stepIndex: step.stepIndex, value: value)
        }
        loggedSteps.append(Self.key(step))
        afterLog(cardID: card.id, restSeconds: card.restSeconds, now: now)
    }

    private func afterLog(cardID: String, restSeconds: Int, now: Date) {
        guard let cards = day?.cards else { return }
        let updated = cards.first { $0.id == cardID }
        let next = updated?.nextStep != nil ? updated : Self.firstOpenCard(in: cards, after: cardID)
        guard let next else {
            stopRest()
            return
        }
        currentCardID = next.id
        if restSeconds > 0 {
            startRest(cardID: next.id, seconds: restSeconds, now: now)
        } else {
            stopRest()
        }
    }

    /// The step "Undo last set" takes back: the last step logged in this workout while it is still done,
    /// else the last done step of the card on screen.
    var undoable: (card: WatchCard, step: WatchStep)? {
        guard let cards = day?.cards else { return nil }
        if let last = loggedSteps.last {
            for card in cards {
                if let step = card.steps.last(where: \.isDone), Self.key(step) == last {
                    return (card, step)
                }
            }
        }
        guard let card = cards.first(where: { $0.id == currentCardID }),
              let step = card.steps.last(where: \.isDone) else { return nil }
        return (card, step)
    }

    func undoLastSet() {
        guard let (card, step) = undoable else { return }
        currentCardID = card.id
        store.undo(exerciseID: step.exerciseID, stepIndex: step.stepIndex)
        if let index = loggedSteps.lastIndex(of: Self.key(step)) {
            loggedSteps.remove(at: index)
        }
        stopRest()
        cancelHold()
    }

    // MARK: Rest

    func startRest(cardID: String, seconds: Int, now: Date = Date()) {
        restTask?.cancel()
        let endsAt = now.addingTimeInterval(TimeInterval(seconds))
        rest = Rest(cardID: cardID, startedAt: now, endsAt: endsAt)
        restTask = Task { [weak self] in
            if seconds > 3 {
                guard await Self.sleep(until: endsAt.addingTimeInterval(-3)) else { return }
                self?.haptics(.notification)
            }
            guard await Self.sleep(until: endsAt) else { return }
            self?.haptics(.success)
            self?.rest = nil
        }
    }

    func stopRest() {
        restTask?.cancel()
        restTask = nil
        rest = nil
    }

    // MARK: Hold

    func startHold(_ card: WatchCard, now: Date = Date()) {
        guard let step = card.nextStep else { return }
        stopRest()
        var timer = HoldTimer()
        timer.start(at: now)
        hold = Hold(cardID: card.id, target: step.target, timer: timer)
        let holdStart = now.addingTimeInterval(TimeInterval(HoldTimer.getReadySeconds))
        let targetAt = holdStart.addingTimeInterval(TimeInterval(step.target))
        holdTask?.cancel()
        holdTask = Task { [weak self] in
            guard await Self.sleep(until: holdStart) else { return }
            self?.haptics(.start)
            guard step.target > 0, await Self.sleep(until: targetAt) else { return }
            self?.haptics(.success)
        }
    }

    /// Logs the held seconds. A stop during 3-2-1, or before one whole second, logs nothing.
    func stopHold(_ card: WatchCard, now: Date = Date()) {
        guard let hold, hold.cardID == card.id else { return }
        let seconds = hold.timer.holdElapsed(at: now)
        cancelHold()
        guard seconds > 0 else { return }
        log(card, value: seconds, now: now)
    }

    func cancelHold() {
        holdTask?.cancel()
        holdTask = nil
        hold = nil
    }

    // MARK: End

    func end(now: Date = Date()) {
        stopRest()
        cancelHold()
        summary = Summary(sets: setsLogged, duration: now.timeIntervalSince(startedAt))
    }

    // MARK: Helpers

    /// The first card after `cardID` (wrapping round) that has a step to do.
    static func firstOpenCard(in cards: [WatchCard], after cardID: String?) -> WatchCard? {
        let start = cardID.flatMap { id in cards.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        let ordered = Array(cards[min(start, cards.count)...]) + Array(cards[..<min(start, cards.count)])
        return ordered.first { $0.nextStep != nil }
    }

    private static func key(_ step: WatchStep) -> String { "\(step.exerciseID)#\(step.stepIndex)" }

    /// false when cancelled.
    private static func sleep(until date: Date) async -> Bool {
        let interval = date.timeIntervalSinceNow
        if interval > 0 {
            do { try await Task.sleep(for: .seconds(interval)) } catch { return false }
        }
        return !Task.isCancelled
    }
}

extension WatchCard {
    /// The step "Done" logs: the first one not done, in card order.
    var nextStep: WatchStep? { steps.first { !$0.isDone } }

    /// "reps", "s" or "" for a session.
    var unitLabel: String {
        switch kind {
        case .reps: return "reps"
        case .seconds: return "s"
        case .session: return ""
        }
    }

    /// "Set 2 of 3" / "Step 3 of 5" for the next step; nil when all steps are done.
    var setLine: String? {
        guard let index = steps.firstIndex(where: { !$0.isDone }) else { return nil }
        return "\(isLadder ? "Step" : "Set") \(index + 1) of \(steps.count)"
    }
}
