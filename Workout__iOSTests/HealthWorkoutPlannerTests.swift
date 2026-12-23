import XCTest
@testable import Workout__iOS

@MainActor
final class HealthWorkoutPlannerTests: XCTestCase {
    private let open = Date(timeIntervalSince1970: 1_000_000)

    /// A training day other than the day of the session, so the key must come from it.
    private var dayDate: Date { open - 3 * 86_400 }

    private func request(setLogTimes: [Date], finishedAt: Date? = nil, start: Date? = nil) -> HealthWorkoutRequest? {
        HealthWorkoutPlanner.request(dayDate: dayDate, setLogTimes: setLogTimes, openedAt: open,
                                     finishedAt: finishedAt, start: start ?? open)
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
