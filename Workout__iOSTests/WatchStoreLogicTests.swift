import XCTest
@testable import Workout__iOS

/// The watch store's pure rules: day rollover, the replace decision and the outdated plan check.
nonisolated final class WatchStoreLogicTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-01-15 12:00:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_768_478_400)

    private func snapshot(generatedAt: Date) -> WatchSnapshot {
        let plan = WatchGtgPlan(id: "p1", name: "Push-ups", unitLabel: "reps", perSet: 5, todayTotal: 10, goal: 50,
                                setsToday: 2, setsGoal: 10)
        let card = WatchCard(id: "c1", title: "Pull-ups", kind: .reps, isLadder: false, restSeconds: 90,
                             steps: [WatchStep(exerciseID: "a", stepIndex: 0, target: 5, isDone: true, loggedValue: 5)])
        let day = WatchDay(dayKey: "2026-01-15", date: generatedAt, cards: [card])
        return WatchSnapshot(isPro: true, generatedAt: generatedAt, days: [day], gtgPlans: [plan])
    }

    private func hours(_ value: Double) -> TimeInterval { value * 3600 }

    // MARK: rolledOver

    func test_rolledOver_sameDay_returnsSnapshotUnchanged() {
        let original = snapshot(generatedAt: now)
        XCTAssertEqual(original.rolledOver(to: now.addingTimeInterval(hours(11)), calendar: calendar), original)
    }

    func test_rolledOver_nextDay_zeroesGtgCountsAndMovesGeneratedAt() {
        let original = snapshot(generatedAt: now)
        let tomorrow = now.addingTimeInterval(hours(13))
        let rolled = original.rolledOver(to: tomorrow, calendar: calendar)
        XCTAssertEqual(rolled.generatedAt, tomorrow)
        XCTAssertEqual(rolled.gtgPlans[0].todayTotal, 0)
        XCTAssertEqual(rolled.gtgPlans[0].setsToday, 0)
        XCTAssertEqual(rolled.gtgPlans[0].goal, 50)
        XCTAssertEqual(rolled.days, original.days, "Days keep their own day keys and steps")
    }

    func test_rolledOver_usesCalendarTimeZone() {
        // 23:30 UTC on the 15th is the 16th in UTC+1.
        var plusOne = Calendar(identifier: .gregorian)
        plusOne.timeZone = TimeZone(secondsFromGMT: 3600)!
        let original = snapshot(generatedAt: now)
        let lateEvening = now.addingTimeInterval(hours(11.5))
        XCTAssertEqual(original.rolledOver(to: lateEvening, calendar: calendar).gtgPlans[0].setsToday, 2)
        XCTAssertEqual(original.rolledOver(to: lateEvening, calendar: plusOne).gtgPlans[0].setsToday, 0)
    }

    // MARK: shouldReplace

    func test_shouldReplace_noShownSnapshot_replaces() {
        XCTAssertTrue(WatchSnapshot.shouldReplace(shownPhoneGeneratedAt: nil, with: snapshot(generatedAt: now)))
    }

    func test_shouldReplace_samePhoneSnapshotAgain_keepsWatchEvents() {
        XCTAssertFalse(WatchSnapshot.shouldReplace(shownPhoneGeneratedAt: now, with: snapshot(generatedAt: now)))
    }

    func test_shouldReplace_differentPhoneSnapshot_replaces() {
        XCTAssertTrue(WatchSnapshot.shouldReplace(shownPhoneGeneratedAt: now,
                                                  with: snapshot(generatedAt: now.addingTimeInterval(1))))
    }

    // MARK: isOutdated

    func test_isOutdated_withinSevenDays_isFalse() {
        let lastCoveredMoment = calendar.startOfDay(for: now).addingTimeInterval(hours(7 * 24) - 1)
        XCTAssertFalse(WatchSnapshot.isOutdated(phoneGeneratedAt: now, at: now, calendar: calendar))
        XCTAssertFalse(WatchSnapshot.isOutdated(phoneGeneratedAt: now, at: lastCoveredMoment, calendar: calendar))
    }

    func test_isOutdated_fromTheEighthDay_isTrue() {
        let eighthDay = calendar.startOfDay(for: now).addingTimeInterval(hours(7 * 24))
        XCTAssertTrue(WatchSnapshot.isOutdated(phoneGeneratedAt: now, at: eighthDay, calendar: calendar))
    }
}
