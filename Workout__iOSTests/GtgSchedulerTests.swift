import XCTest
@testable import Workout__iOS

@MainActor
final class GtgSchedulerTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ hour: Int, _ minute: Int = 0, _ second: Int = 0, day: Int = 20) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day,
                                           hour: hour, minute: minute, second: second))!
    }

    private func times(now: Date, done: Int = 0, goal: Int = 8, last: Date? = nil,
                       start: Int = 9 * 60, end: Int = 20 * 60, interval: Int = 60,
                       calendar override: Calendar? = nil) -> [Date] {
        GtgScheduler.reminderTimes(windowStart: start, windowEnd: end, intervalMinutes: interval,
                                   setsToday: done, setsGoal: goal, lastSetAt: last,
                                   now: now, calendar: override ?? calendar)
    }

    func testBeforeWindowStartsAtWindowStartAndStopsAtGoal() {
        XCTAssertEqual(times(now: date(8)), (9...16).map { date($0) })
    }

    func testFirstTimeIsOneIntervalAfterLastSet() {
        let result = times(now: date(10, 20), done: 3, last: date(10, 5))
        XCTAssertEqual(result, (11...15).map { date($0, 5) })
    }

    func testLastSetFromYesterdayIsIgnored() {
        XCTAssertEqual(times(now: date(8), last: date(19, 30, day: 19)).first, date(9))
    }

    func testGoalMetOrExceededIsEmpty() {
        XCTAssertEqual(times(now: date(10), done: 8, last: date(9, 55)), [])
        XCTAssertEqual(times(now: date(10), done: 9), [])
    }

    func testAfterWindowIsEmpty() {
        XCTAssertEqual(times(now: date(20, 30)), [])
        XCTAssertEqual(times(now: date(20, 0, 1)), [])
    }

    func testWindowEndIsInclusive() {
        XCTAssertEqual(times(now: date(20)), [date(20)])
        XCTAssertEqual(times(now: date(8), start: 18 * 60), [date(18), date(19), date(20)])
    }

    func testNowIsRoundedUpToTheNextMinute() {
        XCTAssertEqual(times(now: date(10, 20, 30)).first, date(10, 21))
    }

    func testNeverBeforeNow() {
        // The interval after an old set has passed already.
        let now = date(14, 40, 10)
        let result = times(now: now, done: 1, last: date(9))
        XCTAssertEqual(result.first, date(14, 41))
        XCTAssertTrue(result.allSatisfy { $0 >= now })
    }

    func testNextIntervalPastWindowEndIsEmpty() {
        XCTAssertEqual(times(now: date(19, 30), done: 1, last: date(19, 30)), [])
    }

    func testZeroIntervalDoesNotHang() {
        XCTAssertEqual(times(now: date(8), goal: 3, interval: 0), [date(9), date(9, 1), date(9, 2)])
    }

    func testWindowIsWallClockOnDaylightSavingDay() {
        var kyiv = Calendar(identifier: .gregorian)
        kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        let now = kyiv.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 1))!
        let nine = kyiv.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 9))!
        XCTAssertEqual(times(now: now, calendar: kyiv).first, nine)
    }
}
