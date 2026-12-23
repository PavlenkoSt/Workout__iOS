import XCTest
@testable import Workout__iOS

/// The watch's own events go again on top of each phone snapshot until the phone acknowledges them.
nonisolated final class WatchPendingEventsTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-01-15 12:00:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_768_478_400)

    private func phoneSnapshot(doneSteps: Int = 0, gtgSets: Int = 2, generatedAt: Date? = nil,
                               acknowledged: [UUID] = []) -> WatchSnapshot {
        let steps = (0..<3).map { index in
            WatchStep(exerciseID: "a", stepIndex: index, target: 5, isDone: index < doneSteps,
                      loggedValue: index < doneSteps ? 5 : nil)
        }
        let card = WatchCard(id: "a", title: "Pull-ups", kind: .reps, isLadder: false, restSeconds: 90, steps: steps)
        let plan = WatchGtgPlan(id: "p1", name: "Push-ups", unitLabel: "reps", perSet: 5, todayTotal: gtgSets * 5,
                                goal: 50, setsToday: gtgSets, setsGoal: 10)
        return WatchSnapshot(isPro: true, generatedAt: generatedAt ?? now.addingTimeInterval(-600),
                             days: [WatchDay(dayKey: "2026-01-15", date: now, cards: [card])],
                             gtgPlans: [plan], appliedEventIDs: acknowledged)
    }

    private func event(_ kind: WatchEvent.Kind, at: Date? = nil) -> WatchEvent {
        WatchEvent(eventID: UUID(), at: at ?? now.addingTimeInterval(-60), kind: kind)
    }

    private func doneFlags(_ snapshot: WatchSnapshot) -> [Bool] {
        snapshot.days[0].cards[0].steps.map(\.isDone)
    }

    func test_oldSnapshot_withAPendingLog_showsTheStepDone() {
        var pending = WatchPendingEvents()
        pending.add(event(.logSet(exerciseID: "a", stepIndex: 1, value: 6)))
        let shown = pending.merge(phoneSnapshot(doneSteps: 1), now: now, calendar: calendar)
        XCTAssertEqual(doneFlags(shown), [true, true, false])
        XCTAssertEqual(shown.days[0].cards[0].steps[1].loggedValue, 6)
        XCTAssertEqual(pending.events.count, 1, "Not acknowledged yet, so it stays")
    }

    func test_acknowledgedEvent_isDropped_andNotApplied() {
        var pending = WatchPendingEvents()
        let logged = event(.logSet(exerciseID: "a", stepIndex: 1, value: 6))
        pending.add(logged)
        // The phone applied the log, then the user undid it on the phone.
        let shown = pending.merge(phoneSnapshot(doneSteps: 1, acknowledged: [logged.eventID]), now: now,
                                  calendar: calendar)
        XCTAssertEqual(doneFlags(shown), [true, false, false], "The phone's state wins once it has the event")
        XCTAssertTrue(pending.events.isEmpty)
    }

    func test_stepAlreadyDoneOnThePhone_staysAsItIs() {
        var pending = WatchPendingEvents()
        pending.add(event(.logSet(exerciseID: "a", stepIndex: 1, value: 6)))
        let phone = phoneSnapshot(doneSteps: 2)
        XCTAssertEqual(pending.merge(phone, now: now, calendar: calendar), phone)
    }

    func test_gtgLog_countsUntilAcknowledged_neverTwice() {
        var pending = WatchPendingEvents()
        let gtg = event(.gtgLog(planID: "p1", value: 5))
        pending.add(gtg)

        let old = pending.merge(phoneSnapshot(gtgSets: 2), now: now, calendar: calendar)
        XCTAssertEqual(old.gtgPlans[0].setsToday, 3)
        XCTAssertEqual(old.gtgPlans[0].todayTotal, 15)

        let acknowledged = pending.merge(phoneSnapshot(gtgSets: 3, generatedAt: now, acknowledged: [gtg.eventID]),
                                         now: now, calendar: calendar)
        XCTAssertEqual(acknowledged.gtgPlans[0].setsToday, 3, "Counted once, by the phone")
        XCTAssertEqual(acknowledged.gtgPlans[0].todayTotal, 15)
        XCTAssertTrue(pending.events.isEmpty)
    }

    func test_gtgLogFromAnEarlierDay_doesNotCountToday() {
        var pending = WatchPendingEvents()
        // 2026-01-15 20:00; the phone snapshot is from 2026-01-16 01:00, five hours later.
        pending.add(event(.gtgLog(planID: "p1", value: 5), at: now.addingTimeInterval(8 * 3600)))
        let nextDay = now.addingTimeInterval(13 * 3600)
        let shown = pending.merge(phoneSnapshot(gtgSets: 0, generatedAt: nextDay), now: nextDay, calendar: calendar)
        XCTAssertEqual(shown.gtgPlans[0].setsToday, 0)
        XCTAssertEqual(pending.events.count, 1, "Not old enough to drop yet")
    }

    func test_logThenUndo_bothPending_netNothing() {
        var pending = WatchPendingEvents()
        pending.add(event(.logSet(exerciseID: "a", stepIndex: 0, value: 5)))
        pending.add(event(.undo(exerciseID: "a", stepIndex: 0)))
        let shown = pending.merge(phoneSnapshot(), now: now, calendar: calendar)
        XCTAssertEqual(doneFlags(shown), [false, false, false])
    }

    func test_eventsOlderThanSixHours_areDropped() {
        var pending = WatchPendingEvents()
        pending.add(event(.logSet(exerciseID: "a", stepIndex: 0, value: 5), at: now.addingTimeInterval(-6 * 3600)))
        let shown = pending.merge(phoneSnapshot(), now: now, calendar: calendar)
        XCTAssertEqual(doneFlags(shown), [false, false, false])
        XCTAssertTrue(pending.events.isEmpty)
    }

    func test_add_keepsOnlySnapshotEvents_once() {
        var pending = WatchPendingEvents()
        let gtg = event(.gtgLog(planID: "p1", value: 5))
        pending.add(gtg)
        pending.add(gtg)
        pending.add(event(.workoutStarted(dayKey: "2026-01-15")))
        pending.add(event(.workoutRecorded(dayKey: "2026-01-15", start: now, end: now)))
        XCTAssertEqual(pending.events, [gtg])
    }

    func test_encoded_roundTrips() throws {
        var pending = WatchPendingEvents()
        pending.add(event(.logHold(exerciseID: "a", stepIndex: 0, seconds: 30)))
        XCTAssertEqual(try WatchPendingEvents(data: pending.encoded()), pending)
    }
}
