import Foundation
import Observation
import os
import WatchKit

/// One workout on the watch: the screen state that a new phone snapshot must not reset
/// (the current page, the rest, the hold) and the counts for the Finished screen.
/// The cards come from the store's snapshot; the day saved at the start is used when the snapshot
/// no longer has it (for example after midnight). The state is saved after each change.
@MainActor
@Observable
final class WatchWorkout {
    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    typealias Rest = WatchWorkoutState.Rest

    struct Hold: Equatable {
        var cardID: String
        var target: Int
        var timer: HoldTimer
    }

    struct Summary: Equatable {
        var sets: Int
        var duration: TimeInterval
    }

    private var state: WatchWorkoutState {
        didSet { if summary == nil { save() } }
    }
    private(set) var hold: Hold?
    /// Set by "End workout".
    private(set) var summary: Summary?

    @ObservationIgnored private let store: WatchStore
    @ObservationIgnored private let stateFileURL: URL?
    @ObservationIgnored private let haptics: (WKHapticType) -> Void
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var holdTask: Task<Void, Never>?
    /// A Health session runs for this workout (started or recovered).
    @ObservationIgnored private var hasHealthSession = false

    /// A new workout of `day`.
    convenience init(day: WatchDay, store: WatchStore, stateFileURL: URL?, now: Date = Date()) {
        let first = Self.firstOpenCard(in: day.cards, after: nil)?.id ?? day.cards.first?.id
        self.init(state: WatchWorkoutState(day: day, startedAt: now, currentCardID: first),
                  store: store, stateFileURL: stateFileURL, now: now)
        save()
    }

    /// A workout from saved state; a rest still running at `now` goes on.
    init(state: WatchWorkoutState, store: WatchStore, stateFileURL: URL?, now: Date = Date(),
         haptics: @escaping (WKHapticType) -> Void = { WKInterfaceDevice.current().play($0) }) {
        var state = state
        state.rest = state.activeRest(at: now)
        self.state = state
        self.store = store
        self.stateFileURL = stateFileURL
        self.haptics = haptics
        if let rest = state.rest { scheduleRest(rest) }
    }

    var dayKey: String { state.dayKey }
    var startedAt: Date { state.startedAt }
    var rest: Rest? { state.rest }
    var setsLogged: Int { state.loggedSteps.count }

    /// The card on screen. nil shows the first page.
    var currentCardID: String? {
        get { state.currentCardID }
        set { if state.currentCardID != newValue { state.currentCardID = newValue } }
    }

    /// The workout's day in the store's snapshot, else the day as it was at the start.
    var day: WatchDay {
        store.snapshot?.days.first { $0.dayKey == state.dayKey } ?? state.day
    }

    // MARK: Sets

    /// Logs the next step of `card` with `value`, then starts the rest (or moves on when the card is done).
    func log(_ card: WatchCard, value: Int, now: Date = Date()) {
        guard let step = card.nextStep else { return }
        let kind: WatchEvent.Kind = card.kind == .seconds
            ? .logHold(exerciseID: step.exerciseID, stepIndex: step.stepIndex, seconds: value)
            : .logSet(exerciseID: step.exerciseID, stepIndex: step.stepIndex, value: value)
        store.send(kind, at: now)
        let refreshed = refreshedDay(after: kind, at: now)
        let cards = refreshed.cards
        let updated = cards.first { $0.id == card.id }
        let next = updated?.nextStep != nil ? updated : Self.firstOpenCard(in: cards, after: card.id)

        var newState = state
        newState.day = refreshed
        newState.recordLogged(Self.key(step))
        if newState.markStartedEventIfNeeded(hasHealthSession: hasHealthSession) {
            store.send(.workoutStarted(dayKey: newState.dayKey), at: now)
            Self.logger.info("Sent workoutStarted at the first set")
        }
        if let next {
            newState.currentCardID = next.id
            newState.rest = card.restSeconds > 0
                ? Rest(cardID: next.id, startedAt: now, endsAt: now.addingTimeInterval(TimeInterval(card.restSeconds)))
                : nil
        } else {
            newState.rest = nil
        }
        state = newState
        restTask?.cancel()
        if let rest = newState.rest { scheduleRest(rest) }
    }

    /// Called when the Health session started or was recovered. Sends `workoutStarted` now when a set
    /// was logged before the session was ready.
    func healthSessionStarted() {
        hasHealthSession = true
        var newState = state
        if newState.markStartedEventIfNeeded(hasHealthSession: true) {
            store.send(.workoutStarted(dayKey: newState.dayKey))
            state = newState
            Self.logger.info("Sent workoutStarted when the Health session started")
        }
    }

    /// The step "Undo last set" takes back: the last step logged in this workout while it is still done,
    /// else the last done step of the card on screen.
    var undoable: (card: WatchCard, step: WatchStep)? {
        let cards = day.cards
        if let last = state.loggedSteps.last {
            for card in cards {
                if let step = card.steps.last(where: \.isDone), Self.key(step) == last {
                    return (card, step)
                }
            }
        }
        guard let card = cards.first(where: { $0.id == state.currentCardID }),
              let step = card.steps.last(where: \.isDone) else { return nil }
        return (card, step)
    }

    func undoLastSet() {
        guard let (card, step) = undoable else { return }
        let kind = WatchEvent.Kind.undo(exerciseID: step.exerciseID, stepIndex: step.stepIndex)
        store.send(kind)
        restTask?.cancel()
        cancelHold()
        var newState = state
        newState.day = refreshedDay(after: kind, at: Date())
        newState.currentCardID = card.id
        newState.removeLogged(Self.key(step))
        newState.rest = nil
        state = newState
    }

    /// The day after `kind`: from the store's snapshot, else the saved day with the event applied.
    private func refreshedDay(after kind: WatchEvent.Kind, at now: Date) -> WatchDay {
        if let live = store.snapshot?.days.first(where: { $0.dayKey == state.dayKey }) { return live }
        let saved = WatchSnapshot(isPro: true, generatedAt: now, days: [state.day], gtgPlans: [])
        return saved.applying(WatchEvent(eventID: UUID(), at: now, kind: kind)).days.first ?? state.day
    }

    // MARK: Rest

    func stopRest() {
        restTask?.cancel()
        restTask = nil
        if state.rest != nil { state.rest = nil }
    }

    /// Haptic `.notification` at 3 s left and `.success` at 0, then the rest ends.
    private func scheduleRest(_ rest: Rest) {
        restTask?.cancel()
        restTask = Task { [weak self] in
            let warnAt = rest.endsAt.addingTimeInterval(-3)
            if warnAt > Date() {
                guard await Self.sleep(until: warnAt) else { return }
                self?.haptics(.notification)
            }
            guard await Self.sleep(until: rest.endsAt) else { return }
            self?.haptics(.success)
            if self?.state.rest == rest { self?.state.rest = nil }
        }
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

    /// Shows the Finished screen and deletes the saved state.
    func end(now: Date = Date()) {
        stopRest()
        cancelHold()
        summary = Summary(sets: setsLogged, duration: now.timeIntervalSince(startedAt))
        Self.deleteState(at: stateFileURL)
    }

    // MARK: Saved state

    private func save() {
        guard let stateFileURL else { return }
        do {
            try FileManager.default.createDirectory(at: stateFileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try state.encoded().write(to: stateFileURL, options: .atomic)
        } catch {
            Self.logger.error("Failed to save the watch workout state: \(String(describing: error), privacy: .public)")
        }
    }

    /// The saved workout, if there is one that may come back at `now`. An old or broken file is deleted.
    static func loadState(at url: URL?, now: Date = Date()) -> WatchWorkoutState? {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let state = try WatchWorkoutState(data: Data(contentsOf: url))
            guard state.isRestorable(at: now) else {
                deleteState(at: url)
                return nil
            }
            return state
        } catch {
            logger.error("Failed to read the watch workout state: \(String(describing: error), privacy: .public)")
            deleteState(at: url)
            return nil
        }
    }

    static func deleteState(at url: URL?) {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            logger.error("Failed to delete the watch workout state: \(String(describing: error), privacy: .public)")
        }
    }

    static var defaultStateFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("watch-workout.json")
    }

    // MARK: Helpers

    /// The first card after `cardID` (wrapping round) that has a step to do.
    static func firstOpenCard(in cards: [WatchCard], after cardID: String?) -> WatchCard? {
        let start = cardID.flatMap { id in cards.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        let split = min(start, cards.count)
        return (Array(cards[split...]) + Array(cards[..<split])).first { $0.nextStep != nil }
    }

    private static func key(_ step: WatchStep) -> String {
        WatchWorkoutState.stepKey(exerciseID: step.exerciseID, stepIndex: step.stepIndex)
    }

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
