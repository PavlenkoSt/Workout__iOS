import HealthKit
import XCTest
@testable import Workout__iOS

/// The saved watch workout state (restore, dedupe, rest) and the phone's Health delete predicate,
/// which must never match the watch workout of the same day.
nonisolated final class WatchWorkoutStateTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_768_478_400)

    private func state() -> WatchWorkoutState {
        let card = WatchCard(id: "c1", title: "Pull-ups", kind: .reps, isLadder: false, restSeconds: 90,
                             steps: [WatchStep(exerciseID: "a", stepIndex: 0, target: 5, isDone: false, loggedValue: nil),
                                     WatchStep(exerciseID: "a", stepIndex: 1, target: 5, isDone: false, loggedValue: nil)])
        return WatchWorkoutState(day: WatchDay(dayKey: "2026-01-15", date: start, cards: [card]),
                                 startedAt: start, currentCardID: "c1")
    }

    // MARK: Logged steps

    func test_recordLogged_sameStepTwice_countsOnce() {
        var state = state()
        state.recordLogged("a#0")
        state.recordLogged("a#0")
        state.recordLogged("a#1")
        XCTAssertEqual(state.loggedSteps, ["a#0", "a#1"])
    }

    func test_removeLogged_takesBackOnlyThatStep() {
        var state = state()
        state.recordLogged("a#0")
        state.recordLogged("a#1")
        state.removeLogged("a#1")
        state.removeLogged("b#0")
        XCTAssertEqual(state.loggedSteps, ["a#0"])
    }

    func test_stepKey_joinsExerciseAndIndex() {
        XCTAssertEqual(WatchWorkoutState.stepKey(exerciseID: "a", stepIndex: 2), "a#2")
    }

    // MARK: workoutStarted

    func test_markStartedEvent_noSets_neverSends() {
        var state = state()
        XCTAssertFalse(state.markStartedEventIfNeeded(hasHealthSession: true))
        XCTAssertFalse(state.startedEventSent)
    }

    func test_markStartedEvent_noHealthSession_doesNotSend() {
        var state = state()
        state.recordLogged("a#0")
        XCTAssertFalse(state.markStartedEventIfNeeded(hasHealthSession: false))
        XCTAssertTrue(state.markStartedEventIfNeeded(hasHealthSession: true), "Sends once the session runs")
    }

    func test_markStartedEvent_sendsOnceAndSurvivesRestore() throws {
        var state = state()
        state.recordLogged("a#0")
        XCTAssertTrue(state.markStartedEventIfNeeded(hasHealthSession: true))
        state.recordLogged("a#1")
        XCTAssertFalse(state.markStartedEventIfNeeded(hasHealthSession: true))
        var restored = try WatchWorkoutState(data: state.encoded())
        XCTAssertTrue(restored.startedEventSent)
        XCTAssertFalse(restored.markStartedEventIfNeeded(hasHealthSession: true), "A recovery does not send it again")
    }

    // MARK: Rest

    func test_activeRest_runningRestStays_endedRestGoes() {
        var state = state()
        state.rest = .init(cardID: "c1", startedAt: start, endsAt: start.addingTimeInterval(90))
        XCTAssertEqual(state.activeRest(at: start.addingTimeInterval(89))?.cardID, "c1")
        XCTAssertNil(state.activeRest(at: start.addingTimeInterval(90)))
    }

    // MARK: Restore

    func test_isRestorable_withinSixHours() {
        let state = state()
        XCTAssertTrue(state.isRestorable(at: start))
        XCTAssertTrue(state.isRestorable(at: start.addingTimeInterval(6 * 3600 - 1)))
        XCTAssertFalse(state.isRestorable(at: start.addingTimeInterval(6 * 3600)))
        XCTAssertFalse(state.isRestorable(at: start.addingTimeInterval(-1)), "A start in the future is not restored")
    }

    func test_encoded_roundTripsEveryField() throws {
        var state = state()
        state.currentCardID = "c1"
        state.rest = .init(cardID: "c1", startedAt: start, endsAt: start.addingTimeInterval(90))
        state.recordLogged("a#0")
        XCTAssertEqual(try WatchWorkoutState(data: state.encoded()), state)
    }

    // MARK: Phone Health delete

    func test_deletePredicate_matchesDayAndThisAppOnly() throws {
        let predicate = try XCTUnwrap(
            HealthKitWorkoutStore.deletePredicate(dayKey: "2026-01-15", source: .default()) as? NSCompoundPredicate
        )
        XCTAssertEqual(predicate.compoundPredicateType, .and)
        XCTAssertEqual(predicate.subpredicates.count, 2)
        let formats = predicate.subpredicates.compactMap { ($0 as? NSPredicate)?.predicateFormat }
        XCTAssertTrue(formats.contains { $0.contains("RepStationDay") && $0.contains("2026-01-15") }, "\(formats)")
        XCTAssertTrue(formats.contains { $0.localizedCaseInsensitiveContains("source") }, "\(formats)")
    }
}
