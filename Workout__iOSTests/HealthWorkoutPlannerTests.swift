import XCTest
@testable import Workout__iOS

@MainActor
final class HealthWorkoutPlannerTests: XCTestCase {
    private let hour: TimeInterval = 3_600
    /// Start of the training day.
    private let dayDate = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_000_000))
    /// The session opens at 10:00 on the training day.
    private var open: Date { dayDate + 10 * hour }

    private func request(setLogTimes: [Date], finishedAt: Date? = nil, start: Date? = nil) -> HealthWorkoutRequest? {
        HealthWorkoutPlanner.request(dayDate: dayDate, setLogTimes: setLogTimes, openedAt: open,
                                     finishedAt: finishedAt, start: start ?? open)
    }

    /// A session opened at `openedAt` that logs one set a minute later and finishes ten minutes later.
    private func session(openedAt: Date) -> HealthWorkoutRequest? {
        HealthWorkoutPlanner.request(dayDate: dayDate, setLogTimes: [openedAt + 60], openedAt: openedAt,
                                     finishedAt: openedAt + 600, start: openedAt)
    }

    func test_request_nilForPastDay() {
        // Yesterday's day opened today to add a forgotten set.
        XCTAssertNil(session(openedAt: dayDate + 2 * 86_400 + 10 * hour))
    }

    func test_request_nilForFutureDay() {
        XCTAssertNil(session(openedAt: dayDate - 86_400 + 10 * hour))
    }

    func test_request_sessionRunningPastMidnight() {
        // Opens 23:30, last set 23:50, finishes 00:10 the next day.
        let openedAt = dayDate + 23.5 * hour
        let finishedAt = openedAt + 40 * 60
        XCTAssertGreaterThan(finishedAt, dayDate + 24 * hour)

        let result = HealthWorkoutPlanner.request(dayDate: dayDate, setLogTimes: [openedAt + 20 * 60],
                                                  openedAt: openedAt, finishedAt: finishedAt, start: openedAt)

        XCTAssertEqual(result, HealthWorkoutRequest(dayKey: HealthWorkoutPlanner.dayKey(for: dayDate),
                                                    start: openedAt, end: finishedAt))
    }

    func test_request_openedInGraceAfterMidnight_keepsTrainingDayKey() {
        // 03:00 the next calendar day: the key must still be the training day, not the session's date.
        let openedAt = dayDate + 27 * hour
        XCTAssertNotEqual(HealthWorkoutPlanner.dayKey(for: openedAt), HealthWorkoutPlanner.dayKey(for: dayDate))

        XCTAssertEqual(session(openedAt: openedAt),
                       HealthWorkoutRequest(dayKey: HealthWorkoutPlanner.dayKey(for: dayDate),
                                            start: openedAt, end: openedAt + 600))
    }

    func test_request_nilWhenOpenedAfterGrace() {
        XCTAssertNil(session(openedAt: dayDate + 31 * hour))
    }

    func test_dayKey_formatsYearMonthDay() throws {
        let calendar = Calendar.current
        let date = try XCTUnwrap(Calendar(identifier: .gregorian)
            .date(from: DateComponents(year: 2026, month: 3, day: 5, hour: 10)))

        XCTAssertEqual(HealthWorkoutPlanner.dayKey(for: date, calendar: calendar), "2026-03-05")
    }

    func test_request_nilWhenNoSetInSession() {
        XCTAssertNil(request(setLogTimes: [open - 300, open - 1], finishedAt: open + 600))
    }

    func test_request_nilWhenNoSets() {
        XCTAssertNil(request(setLogTimes: [], finishedAt: open + 600))
    }

    func test_request_finishUsesFinishTime() {
        let start = open - 120

        let result = request(setLogTimes: [open + 60, open + 300], finishedAt: open + 600, start: start)

        XCTAssertEqual(result, HealthWorkoutRequest(dayKey: HealthWorkoutPlanner.dayKey(for: dayDate),
                                                    start: start, end: open + 600))
    }

    func test_request_closeUsesLastSessionSet() {
        let result = request(setLogTimes: [open + 300, open - 60, open + 60])

        XCTAssertEqual(result?.end, open + 300)
    }

    func test_request_clampsEndAfterStart() {
        let result = request(setLogTimes: [open])

        XCTAssertEqual(result?.end, open + 1)
    }
}
