import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class GtgViewModelTests: XCTestCase {
    private var container: ModelContainer!
    private var repository: GtgRepository!
    private var scheduler: FakeNotificationScheduler!
    private var clock: Date!
    private var viewModel: GtgViewModel!

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ hour: Int, _ minute: Int = 0, day: Int = 22) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
        repository = GtgRepository(context: container.mainContext)
        scheduler = FakeNotificationScheduler()
        clock = date(14, 10)
        let reminders = GtgReminders(scheduler: scheduler, repository: repository, calendar: calendar,
                                     now: { [unowned self] in self.clock })
        viewModel = GtgViewModel(repository: repository, reminders: reminders, calendar: calendar,
                                 now: { [unowned self] in self.clock })
    }

    private func onlyPlan() throws -> GtgPlan {
        let plans = try repository.plans()
        XCTAssertEqual(plans.count, 1)
        return try XCTUnwrap(plans.first)
    }

    // MARK: - Create

    func testCreateWithMaxFillsPerSetAtHalfTheMax() throws {
        XCTAssertEqual(viewModel.create(name: "  Pull-ups ", unit: .reps, max: 15), .created)

        let plan = try onlyPlan()
        XCTAssertEqual(plan.name, "Pull-ups")
        XCTAssertEqual(plan.perSet, 8)
        XCTAssertEqual(plan.maxValue, 15)
        XCTAssertEqual(plan.maxTestedAt, clock)
        XCTAssertEqual(plan.setsGoal, 8)
        XCTAssertTrue(plan.isActive)
    }

    func testCreateKeepsAnEditedPerSetAndAllFields() throws {
        viewModel.create(name: "Plank", unit: .sec, max: 60, perSet: 20, setsGoal: 5, remindersOn: true,
                         windowStart: 480, windowEnd: 1080, interval: 90)

        let plan = try onlyPlan()
        XCTAssertEqual(plan.unit, .sec)
        XCTAssertEqual(plan.perSet, 20)
        XCTAssertEqual(plan.setsGoal, 5)
        XCTAssertTrue(plan.remindersOn)
        XCTAssertEqual(plan.windowStart, 480)
        XCTAssertEqual(plan.windowEnd, 1080)
        XCTAssertEqual(plan.intervalMinutes, 90)
    }

    func testCreateWithoutMaxHasNoTestDate() throws {
        viewModel.create(name: "Dips", unit: .reps, max: nil, perSet: 5)

        let plan = try onlyPlan()
        XCTAssertNil(plan.maxValue)
        XCTAssertNil(plan.maxTestedAt)
        XCTAssertEqual(plan.perSet, 5)
    }

    func testNewPlansGoLast() throws {
        viewModel.isPro = true
        viewModel.create(name: "A", unit: .reps, max: 10)
        viewModel.create(name: "B", unit: .reps, max: 10)

        XCTAssertEqual(try repository.plans().map(\.name), ["A", "B"])
        XCTAssertEqual(try repository.plans().map(\.order), [0, 1])
    }

    // MARK: - Free limit

    func testSecondActivePlanForAFreeUserNeedsPro() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)

        XCTAssertEqual(viewModel.create(name: "Dips", unit: .reps, max: 20), .needsPro)
        XCTAssertEqual(try repository.plans().map(\.name), ["Pull-ups"])
    }

    func testProUserMayHaveManyActivePlans() throws {
        viewModel.isPro = true
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)

        XCTAssertEqual(viewModel.create(name: "Dips", unit: .reps, max: 20), .created)
        XCTAssertEqual(viewModel.activePlanCount, 2)
    }

    func testFreeUserMayCreateAPlanWhenTheOtherIsPaused() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        XCTAssertTrue(viewModel.setPaused(try onlyPlan(), true))

        XCTAssertEqual(viewModel.create(name: "Dips", unit: .reps, max: 20), .created)
        XCTAssertEqual(try repository.plans().count, 2)
    }

    func testFreeUserCannotResumeASecondPlan() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let first = try onlyPlan()
        viewModel.setPaused(first, true)
        viewModel.create(name: "Dips", unit: .reps, max: 20)

        XCTAssertFalse(viewModel.setPaused(first, false))
        XCTAssertFalse(first.isActive)

        viewModel.isPro = true
        XCTAssertTrue(viewModel.setPaused(first, false))
        XCTAssertTrue(first.isActive)
    }

    // MARK: - Log

    func testLogNilLogsPerSetNow() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()

        viewModel.log(plan, value: nil)

        XCTAssertEqual(plan.sets.map(\.value), [8])
        XCTAssertEqual(plan.sets.first?.loggedAt, clock)
    }

    func testLogValueLogsThatValue() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()

        viewModel.log(plan, value: 5)
        viewModel.log(plan, value: 0)

        XCTAssertEqual(plan.sets.map(\.value), [5])
    }

    func testDeleteSetRemovesIt() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()
        viewModel.log(plan)
        viewModel.log(plan, value: 3)

        let three = try XCTUnwrap(plan.sets.first { $0.value == 3 })
        viewModel.deleteSet(three)

        XCTAssertEqual(plan.sets.map(\.value), [8])
    }

    // MARK: - Max, pause, delete, edit

    func testUpdateMaxRecomputesPerSetAndDatesTheTest() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()
        clock = date(9, day: 30)

        viewModel.updateMax(plan, max: 20)

        XCTAssertEqual(plan.maxValue, 20)
        XCTAssertEqual(plan.perSet, 10)
        XCTAssertEqual(plan.maxTestedAt, clock)
    }

    func testUpdateMaxKeepsAnEditedPerSet() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()

        viewModel.updateMax(plan, max: 20, perSet: 7)

        XCTAssertEqual(plan.perSet, 7)
    }

    func testUpdateDatesTheTestOnlyWhenTheMaxChanges() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()
        let created = clock
        clock = date(9, day: 30)
        var fields = GtgPlanFields(name: "Chin-ups", unit: .reps, max: 15, perSet: 6, setsGoal: 10,
                                   remindersOn: false, windowStart: 540, windowEnd: 1200, interval: 45)

        viewModel.update(plan, with: fields)
        XCTAssertEqual(plan.name, "Chin-ups")
        XCTAssertEqual(plan.perSet, 6)
        XCTAssertEqual(plan.setsGoal, 10)
        XCTAssertEqual(plan.intervalMinutes, 45)
        XCTAssertEqual(plan.maxTestedAt, created)

        fields.max = 18
        viewModel.update(plan, with: fields)
        XCTAssertEqual(plan.maxTestedAt, clock)
    }

    func testDeleteRemovesThePlanAndItsSets() throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15)
        let plan = try onlyPlan()
        viewModel.log(plan)

        viewModel.delete(plan)

        XCTAssertTrue(try repository.plans().isEmpty)
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<GtgSet>()).isEmpty)
    }

    // MARK: - Reminders

    func testEveryChangeReplansReminders() async throws {
        viewModel.create(name: "Pull-ups", unit: .reps, max: 15, remindersOn: true)
        await viewModel.lastReplan?.value
        XCTAssertEqual(scheduler.store.first?.at, date(15))

        let plan = try onlyPlan()
        viewModel.log(plan)
        await viewModel.lastReplan?.value
        XCTAssertEqual(scheduler.store.first?.at, date(15, 10))
        XCTAssertEqual(scheduler.store.first?.title, "Pull-ups · set 2 of 8")

        viewModel.setPaused(plan, true)
        await viewModel.lastReplan?.value
        XCTAssertTrue(scheduler.store.isEmpty)
    }

    // MARK: - Stations

    func testStationsCycleByPlanOrderAndStayWhenAPlanPauses() throws {
        viewModel.isPro = true
        for name in ["A", "B", "C", "D"] {
            viewModel.create(name: name, unit: name == "B" ? .sec : .reps, max: 10)
        }
        let plans = try repository.plans()
        plans[0].isActive = false

        let stations = GtgViewModel.stations(for: plans.reversed())

        XCTAssertEqual(plans.map { stations[$0.id] }, [.lime, .orange, .green, .lime])
    }

    // MARK: - Home strip

    func testStripNamesTwoPlansThenCountsTheRest() throws {
        viewModel.isPro = true
        for name in ["Pull-ups", "Dips", "L-sit", "Push-ups"] {
            viewModel.create(name: name, unit: .reps, max: 10, setsGoal: 6)
        }
        let plans = try repository.plans()
        viewModel.log(plans[0])
        viewModel.log(plans[0])
        try repository.logSet(plans[1], value: 5, at: date(9, day: 21))

        XCTAssertEqual(GtgTodayStrip.summary(plans, now: clock, calendar: calendar),
                       "GtG · Pull-ups 2/6 · Dips 0/6 · +2")
        XCTAssertEqual(GtgTodayStrip.summary(Array(plans.prefix(1)), now: clock, calendar: calendar),
                       "GtG · Pull-ups 2/6")
    }
}
