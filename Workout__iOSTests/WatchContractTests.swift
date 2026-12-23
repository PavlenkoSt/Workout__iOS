import XCTest
@testable import Workout__iOS

/// Deliberately not `@MainActor`: the watch contract must be usable from any context.
nonisolated final class WatchContractTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-01-15 12:00:00 UTC, with a fraction to catch lossy date coding.
    private let now = Date(timeIntervalSince1970: 1_768_478_400.125)

    private func step(_ exerciseID: String, _ index: Int, done: Bool = false, value: Int? = nil) -> WatchStep {
        WatchStep(exerciseID: exerciseID, stepIndex: index, target: 8, isDone: done, loggedValue: value)
    }

    /// Two exercises that alternate across one session card.
    private func snapshot(_ steps: [WatchStep]? = nil) -> WatchSnapshot {
        let card = WatchCard(id: "c1", title: "Pull-ups", kind: .session, isLadder: false, restSeconds: 90,
                             steps: steps ?? [step("a", 0), step("b", 0), step("a", 1), step("b", 1)])
        let day = WatchDay(dayKey: "2026-01-15", date: now, cards: [card])
        let plan = WatchGtgPlan(id: "p1", name: "Push-ups", unitLabel: "reps", perSet: 5, todayTotal: 10, goal: 50,
                                setsToday: 2, setsGoal: 10)
        return WatchSnapshot(isPro: true, generatedAt: now, days: [day], gtgPlans: [plan])
    }

    private func event(_ kind: WatchEvent.Kind) -> WatchEvent {
        WatchEvent(eventID: UUID(), at: now, kind: kind)
    }

    private func steps(_ snapshot: WatchSnapshot) -> [WatchStep] {
        snapshot.days[0].cards[0].steps
    }

    // MARK: Codec

    func test_userInfo_roundTripsEveryEventKind() throws {
        let kinds: [WatchEvent.Kind] = [
            .logSet(exerciseID: "a", stepIndex: 1, value: 8),
            .logHold(exerciseID: "a", stepIndex: 2, seconds: 30),
            .undo(exerciseID: "a", stepIndex: 0),
            .gtgLog(planID: "p1", value: 5),
            .workoutStarted(dayKey: "2026-01-15"),
            .workoutRecorded(dayKey: "2026-01-15", start: now, end: now + 600.5),
        ]
        for kind in kinds {
            let sent = event(kind)
            let userInfo = try sent.userInfo()
            XCTAssertEqual(Array(userInfo.keys), ["event"])
            XCTAssertTrue(userInfo["event"] is Data)
            XCTAssertEqual(try WatchEvent(userInfo: userInfo), sent)
        }
    }

    func test_context_roundTripsSnapshot() throws {
        let sent = snapshot([step("a", 0, done: true, value: 7), step("a", 1)])
        let context = try sent.context()
        XCTAssertEqual(Array(context.keys), ["snapshot"])
        XCTAssertTrue(context["snapshot"] is Data)
        XCTAssertEqual(try WatchSnapshot(context: context), sent)
    }

    func test_initUserInfo_throwsForMissingOrGarbledPayload() {
        XCTAssertThrowsError(try WatchEvent(userInfo: [:]))
        XCTAssertThrowsError(try WatchEvent(userInfo: ["event": "not data"]))
        XCTAssertThrowsError(try WatchEvent(userInfo: ["event": Data("junk".utf8)]))
    }

    func test_initContext_throwsForMissingOrGarbledPayload() {
        XCTAssertThrowsError(try WatchSnapshot(context: [:]))
        XCTAssertThrowsError(try WatchSnapshot(context: ["snapshot": "not data"]))
        XCTAssertThrowsError(try WatchSnapshot(context: ["snapshot": Data("junk".utf8)]))
    }

    // MARK: Apply

    func test_applying_logSetMarksFirstUndoneStep() {
        let result = snapshot().applying(event(.logSet(exerciseID: "a", stepIndex: 0, value: 6)))
        XCTAssertEqual(steps(result), [step("a", 0, done: true, value: 6), step("b", 0), step("a", 1), step("b", 1)])
    }

    func test_applying_logHoldMarksStepWithSeconds() {
        let result = snapshot().applying(event(.logHold(exerciseID: "b", stepIndex: 0, seconds: 30)))
        XCTAssertEqual(steps(result)[1], step("b", 0, done: true, value: 30))
    }

    func test_applying_logSetForDoneStepChangesNothing() {
        let before = snapshot([step("a", 0, done: true, value: 8), step("a", 1)])
        XCTAssertEqual(before.applying(event(.logSet(exerciseID: "a", stepIndex: 0, value: 3))), before)
    }

    func test_applying_logSetBeyondNextStepChangesNothing() {
        let before = snapshot()
        XCTAssertEqual(before.applying(event(.logSet(exerciseID: "a", stepIndex: 1, value: 3))), before)
    }

    func test_applying_logSetForUnknownExerciseChangesNothing() {
        let before = snapshot()
        XCTAssertEqual(before.applying(event(.logSet(exerciseID: "zz", stepIndex: 0, value: 3))), before)
    }

    func test_applying_undoUnmarksOnlyLastDoneStep() {
        let before = snapshot([step("a", 0, done: true, value: 8), step("a", 1, done: true, value: 7), step("a", 2)])
        XCTAssertEqual(before.applying(event(.undo(exerciseID: "a", stepIndex: 0))), before)
        XCTAssertEqual(before.applying(event(.undo(exerciseID: "a", stepIndex: 2))), before)
        let result = before.applying(event(.undo(exerciseID: "a", stepIndex: 1)))
        XCTAssertEqual(steps(result), [step("a", 0, done: true, value: 8), step("a", 1), step("a", 2)])
    }

    func test_applying_gtgLogAddsToTodayTotal() {
        let result = snapshot().applying(event(.gtgLog(planID: "p1", value: 5)))
        XCTAssertEqual(result.gtgPlans[0].todayTotal, 15)
        XCTAssertEqual(result.gtgPlans[0].setsToday, 3)
        XCTAssertEqual(result.gtgPlans[0].setsGoal, 10)
        XCTAssertEqual(result.days, snapshot().days)
    }

    func test_applying_gtgLogForUnknownPlanChangesNothing() {
        let before = snapshot()
        XCTAssertEqual(before.applying(event(.gtgLog(planID: "zz", value: 5))), before)
    }

    func test_applying_workoutEventsChangeNothing() {
        let before = snapshot()
        XCTAssertEqual(before.applying(event(.workoutStarted(dayKey: "2026-01-15"))), before)
        XCTAssertEqual(before.applying(event(.workoutRecorded(dayKey: "2026-01-15", start: now, end: now + 60))), before)
    }

    // MARK: Day lookup

    func test_dayFor_picksByDayKeyOfGivenDate() {
        var value = snapshot()
        value.days.append(WatchDay(dayKey: "2026-01-16", date: now + 86_400, cards: []))
        XCTAssertEqual(value.day(for: now + 86_400, calendar: calendar)?.dayKey, "2026-01-16")
        XCTAssertEqual(value.day(for: now - 3_600, calendar: calendar)?.dayKey, "2026-01-15")
        XCTAssertNil(value.day(for: now + 3 * 86_400, calendar: calendar))
    }

    func test_dayKey_usesCalendarTimeZoneAndMatchesPlanner() {
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        // 12:00 UTC + 4 h is already the next day in Tokyo.
        let late = now + 4 * 3_600
        XCTAssertEqual(DayKey.string(for: late, calendar: calendar), "2026-01-15")
        XCTAssertEqual(DayKey.string(for: late, calendar: tokyo), "2026-01-16")
        XCTAssertEqual(HealthWorkoutPlanner.dayKey(for: late, calendar: tokyo), "2026-01-16")
    }
}
