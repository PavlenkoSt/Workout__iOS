import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class GtgProgressTests: XCTestCase {
    private var container: ModelContainer!
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv")!
        return calendar
    }()

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
    }

    private func date(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private var now: Date { date(20, 15) }

    private func makePlan(goal: Int = 2, sets: [(Date, Int)] = []) -> GtgPlan {
        let plan = GtgPlan(name: "Pull-ups", unit: .reps, perSet: 5, setsGoal: goal)
        container.mainContext.insert(plan)
        for (loggedAt, value) in sets {
            let set = GtgSet(value: value, loggedAt: loggedAt)
            container.mainContext.insert(set)
            set.plan = plan
        }
        return plan
    }

    /// `count` sets of 5 on each of the given March days.
    private func days(_ days: [Int], count: Int = 2) -> [(Date, Int)] {
        days.flatMap { day in (0..<count).map { (date(day, 9, $0), 5) } }
    }

    func testPerSetIsHalfOfMaxAtLeastOne() {
        XCTAssertEqual(GtgProgress.perSet(fromMax: 15), 8)
        XCTAssertEqual(GtgProgress.perSet(fromMax: 10), 5)
        XCTAssertEqual(GtgProgress.perSet(fromMax: 1), 1)
        XCTAssertEqual(GtgProgress.perSet(fromMax: 0), 1)
    }

    func testUnitMapsOverRawValue() {
        let plan = makePlan()
        plan.unit = .sec
        XCTAssertEqual(plan.unitRaw, 1)
        plan.unitRaw = 0
        XCTAssertEqual(plan.unit, .reps)
    }

    func testSetsTodaySplitsAtMidnight() {
        let plan = makePlan(sets: [(date(20, 0, 10), 6), (date(19, 23, 50), 5)])
        let today = GtgProgress.setsToday(plan, now: now, calendar: calendar)
        XCTAssertEqual(today.map(\.value), [6])
    }

    func testSetsTodayOldestFirst() {
        let plan = makePlan(sets: [(date(20, 14), 7), (date(20, 9), 5), (date(20, 11), 6)])
        XCTAssertEqual(GtgProgress.setsToday(plan, now: now, calendar: calendar).map(\.value), [5, 6, 7])
    }

    func testDayTotalsIncludeZeroDaysOldestFirst() {
        let plan = makePlan(sets: [(date(20, 9), 5), (date(20, 10), 6), (date(18, 9), 4), (date(10, 9), 99)])
        let totals = GtgProgress.dayTotals(plan, days: 3, now: now, calendar: calendar)
        XCTAssertEqual(totals.map(\.day), [date(18, 0), date(19, 0), date(20, 0)])
        XCTAssertEqual(totals.map(\.total), [4, 0, 11])
        XCTAssertEqual(totals.map(\.sets), [1, 0, 2])
    }

    func testDayTotalsAcrossDaylightSavingChange() {
        // Kyiv moves its clocks on 29 March 2026.
        let plan = makePlan(sets: [(date(29, 23, 30), 3)])
        let totals = GtgProgress.dayTotals(plan, days: 3, now: date(30, 12), calendar: calendar)
        XCTAssertEqual(totals.map(\.day), [date(28, 0), date(29, 0), date(30, 0)])
        XCTAssertEqual(totals.map(\.total), [0, 3, 0])
    }

    func testStreakIgnoresUnmetToday() {
        let plan = makePlan(sets: days([17, 18, 19]) + days([20], count: 1))
        XCTAssertEqual(GtgProgress.streak(plan, now: now, calendar: calendar), 3)
    }

    func testStreakCountsMetToday() {
        let plan = makePlan(sets: days([18, 19, 20]))
        XCTAssertEqual(GtgProgress.streak(plan, now: now, calendar: calendar), 3)
    }

    func testStreakBreaksOnEmptyOrShortDay() {
        XCTAssertEqual(GtgProgress.streak(makePlan(sets: days([16, 17, 19])), now: now, calendar: calendar), 1)
        let short = makePlan(sets: days([17, 19]) + days([18], count: 1))
        XCTAssertEqual(GtgProgress.streak(short, now: now, calendar: calendar), 1)
        XCTAssertEqual(GtgProgress.streak(makePlan(), now: now, calendar: calendar), 0)
    }

    func testBestDayTotal() {
        let plan = makePlan(sets: [(date(18, 9), 8), (date(18, 10), 8), (date(19, 9), 15), (date(20, 9), 5)])
        XCTAssertEqual(GtgProgress.bestDayTotal(plan, calendar: calendar), 16)
        XCTAssertEqual(GtgProgress.bestDayTotal(makePlan(), calendar: calendar), 0)
    }

    func testNeedsRetest() {
        let plan = makePlan()
        XCTAssertTrue(GtgProgress.needsRetest(plan, now: now))
        plan.maxTestedAt = date(10, 15)
        XCTAssertFalse(GtgProgress.needsRetest(plan, now: now))
        plan.maxTestedAt = date(5, 15)
        XCTAssertTrue(GtgProgress.needsRetest(plan, now: now))
    }
}
