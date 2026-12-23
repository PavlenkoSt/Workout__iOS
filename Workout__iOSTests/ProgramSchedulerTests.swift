import SwiftData
import XCTest
@testable import Workout__iOS

@MainActor
final class ProgramSchedulerTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func dates(count: Int, weekdays: Set<Int> = [1, 3, 5], from: Date) -> [Date] {
        ProgramScheduler.dates(count: count, weekdays: weekdays, from: from, calendar: calendar)
    }

    func test_weekday_mondayIsOne_sundayIsSeven() {
        XCTAssertEqual(ProgramScheduler.weekday(of: date(2026, 12, 21), calendar: calendar), 1)
        XCTAssertEqual(ProgramScheduler.weekday(of: date(2026, 12, 27), calendar: calendar), 7)
    }

    func test_dates_startOnChosenWeekday_includesToday() {
        XCTAssertEqual(dates(count: 4, from: date(2026, 12, 23)),
                       [date(2026, 12, 23), date(2026, 12, 25), date(2026, 12, 28), date(2026, 12, 30)])
    }

    func test_dates_startOnOtherWeekday_beginsNextChosen() {
        XCTAssertEqual(dates(count: 1, from: date(2026, 12, 22)), [date(2026, 12, 23)])
    }

    func test_dates_startAt2350_countsToday() {
        XCTAssertEqual(dates(count: 1, from: date(2026, 12, 23, hour: 23, minute: 50)),
                       [date(2026, 12, 23)])
    }

    func test_dates_acrossDST_stayOnWeekdays() {
        let result = dates(count: 4, from: date(2027, 3, 26))

        XCTAssertEqual(result, [date(2027, 3, 26), date(2027, 3, 29), date(2027, 3, 31), date(2027, 4, 2)])
        XCTAssertEqual(result.map { ProgramScheduler.weekday(of: $0, calendar: calendar) }, [5, 1, 3, 5])
        for day in result {
            XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: day),
                           DateComponents(hour: 0, minute: 0))
        }
    }

    func test_dates_emptyWeekdays_returnsEmpty() {
        XCTAssertEqual(dates(count: 4, weekdays: [], from: date(2026, 12, 23)), [])
    }

    func test_dates_noCountOrNoValidWeekday_returnsEmpty() {
        XCTAssertEqual(dates(count: 0, from: date(2026, 12, 23)), [])
        XCTAssertEqual(dates(count: -1, from: date(2026, 12, 23)), [])
        XCTAssertEqual(dates(count: 4, weekdays: [0, 8], from: date(2026, 12, 23)), [])
    }

    func test_enrollment_weekdaysRoundTrip() throws {
        let container = try TestModelContainer.make()
        let enrollment = ProgramEnrollment(programID: "p", startDate: date(2026, 12, 23), weekdays: [5, 1, 3])
        container.mainContext.insert(enrollment)
        try container.mainContext.save()

        XCTAssertEqual(enrollment.weekdaysRaw, [1, 3, 5])
        XCTAssertEqual(enrollment.weekdays, [1, 3, 5])

        enrollment.weekdays = [7, 2]
        XCTAssertEqual(enrollment.weekdaysRaw, [2, 7])

        try container.mainContext.save()
        let saved = try ModelContext(container).fetch(FetchDescriptor<ProgramEnrollment>())
        XCTAssertEqual(saved.first?.weekdays, [2, 7])
    }
}
