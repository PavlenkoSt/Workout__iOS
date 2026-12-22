import XCTest
import SwiftData
import UserNotifications
@testable import Workout__iOS

@MainActor
final class FakeNotificationScheduler: NotificationScheduling {
    struct Added: Equatable {
        let id: String
        let at: Date
        let title: String
        let body: String
        let category: String
        let userInfo: [String: String]
    }

    /// What the system would hold now, in add order.
    var store: [Added] = []
    var added: [Added] = []
    var removed: [String] = []
    var categories: [GtgReminderCategory] = []
    var status: UNAuthorizationStatus = .authorized
    var authorizationRequests = 0

    func pending(prefix: String) async -> [String] {
        store.map(\.id).filter { $0.hasPrefix(prefix) }
    }

    func add(id: String, at: Date, title: String, body: String, category: String, userInfo: [String: String]) {
        let item = Added(id: id, at: at, title: title, body: body, category: category, userInfo: userInfo)
        store.removeAll { $0.id == id }
        store.append(item)
        added.append(item)
    }

    func remove(ids: [String]) {
        removed.append(contentsOf: ids)
        store.removeAll { ids.contains($0.id) }
    }

    func register(categories: [GtgReminderCategory]) {
        self.categories = categories
    }

    func authorizationStatus() async -> UNAuthorizationStatus { status }

    func requestAuthorization() async {
        authorizationRequests += 1
    }
}

@MainActor
final class GtgRemindersTests: XCTestCase {
    private var container: ModelContainer!
    private var repository: GtgRepository!
    private var scheduler: FakeNotificationScheduler!
    private var clock: Date!
    private var reminders: GtgReminders!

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
        reminders = GtgReminders(scheduler: scheduler, repository: repository, calendar: calendar,
                                 now: { [unowned self] in self.clock })
    }

    @discardableResult
    private func makePlan(_ name: String = "Pull-ups", unit: GtgUnit = .reps, perSet: Int = 4, goal: Int = 8,
                          remindersOn: Bool = true, interval: Int = 60, isActive: Bool = true) throws -> GtgPlan {
        let plan = GtgPlan(name: name, unit: unit, perSet: perSet, setsGoal: goal, remindersOn: remindersOn,
                           intervalMinutes: interval, isActive: isActive)
        try repository.add(plan)
        return plan
    }

    private func id(_ plan: GtgPlan, _ date: Date) -> String {
        "gtg.\(plan.id.uuidString).\(Int(date.timeIntervalSince1970 / 60))"
    }

    private func snoozeID(_ plan: GtgPlan, _ date: Date) -> String {
        "gtg.\(plan.id.uuidString).s.\(Int(date.timeIntervalSince1970 / 60))"
    }

    private func replan() async throws {
        await reminders.replan(plans: try repository.plans(), now: clock)
    }

    // MARK: - Replan

    func testReplanAddsTodaysRemainingTimesAndTomorrowsFullGrid() async throws {
        let plan = try makePlan()
        try repository.logSet(plan, value: 4, at: date(12))
        try repository.logSet(plan, value: 4, at: date(13, 30))

        try await replan()

        let today = (14...19).map { date($0, 30) }
        let tomorrow = (9...16).map { date($0, day: 23) }
        XCTAssertEqual(scheduler.added.map(\.at), today + tomorrow)
        XCTAssertEqual(scheduler.added.map(\.id), (today + tomorrow).map { id(plan, $0) })
        XCTAssertEqual(scheduler.added.map(\.title),
                       (3...8).map { "Pull-ups · set \($0) of 8" } + (1...8).map { "Pull-ups · set \($0) of 8" })
        XCTAssertTrue(scheduler.added.allSatisfy { $0.body == "4 easy reps. Not to failure." })
        XCTAssertTrue(scheduler.added.allSatisfy { $0.category == "gtg.reminder.\(plan.id.uuidString)" })
        XCTAssertTrue(scheduler.added.allSatisfy { $0.userInfo == ["planID": plan.id.uuidString] })
    }

    func testReplanRemovesEveryEarlierGtgReminderButNotOthers() async throws {
        try makePlan()
        scheduler.add(id: "gtg.OLD-PLAN.123", at: date(15), title: "", body: "", category: "", userInfo: [:])
        scheduler.add(id: "rest-timer", at: date(15), title: "", body: "", category: "", userInfo: [:])
        scheduler.added = []

        try await replan()

        XCTAssertEqual(scheduler.removed, ["gtg.OLD-PLAN.123"])
        XCTAssertTrue(scheduler.store.contains { $0.id == "rest-timer" })
        XCTAssertFalse(scheduler.store.contains { $0.id == "gtg.OLD-PLAN.123" })
    }

    func testSecondReplanReplacesTheFirst() async throws {
        let plan = try makePlan()
        try await replan()
        let first = scheduler.store.map(\.id)

        try repository.logSet(plan, value: 4, at: date(14, 10))
        try await replan()

        XCTAssertEqual(Set(scheduler.removed), Set(first))
        XCTAssertEqual(scheduler.store.first?.at, date(15, 10))
        XCTAssertEqual(scheduler.store.first?.title, "Pull-ups · set 2 of 8")
    }

    func testPausedPlanOrRemindersOffGetsNothing() async throws {
        try makePlan("Dips", isActive: false)
        try makePlan("Rows", remindersOn: false)

        try await replan()

        XCTAssertEqual(scheduler.added, [])
        XCTAssertEqual(scheduler.categories, [])
    }

    func testGoalMetGetsNothingMoreTodayOnlyTomorrowsGrid() async throws {
        let plan = try makePlan(goal: 2)
        try repository.logSet(plan, value: 4, at: date(10))
        try repository.logSet(plan, value: 4, at: date(12))

        try await replan()

        XCTAssertEqual(scheduler.added.map(\.at), [date(9, day: 23), date(10, day: 23)])
    }

    func testAfterWindowEndOnlyTomorrowsGrid() async throws {
        try makePlan()
        clock = date(21)

        try await replan()

        XCTAssertEqual(scheduler.added.map(\.at), (9...16).map { date($0, day: 23) })
    }

    func testTomorrowsGridStartsAtWindowStartEvenAfterASetToday() async throws {
        let plan = try makePlan(goal: 3, interval: 30)
        try repository.logSet(plan, value: 4, at: date(19, 50))
        clock = date(19, 55)

        try await replan()

        XCTAssertEqual(scheduler.added.map(\.at), [date(9, day: 23), date(9, 30, day: 23), date(10, day: 23)])
        XCTAssertEqual(scheduler.added.map(\.title), (1...3).map { "Pull-ups · set \($0) of 3" })
    }

    func testCapKeepsTodayBeforeTomorrow() async throws {
        for name in ["A", "B", "C", "D", "E"] {
            try makePlan(name, goal: 13)
        }
        clock = date(19, 30)

        try await replan()

        // 5 plans x 1 time today (20:00) + 5 x 12 tomorrow (9:00-20:00) = 65; the latest 5 drop.
        XCTAssertEqual(scheduler.added.count, GtgReminders.maxPending)
        let times = scheduler.added.map(\.at)
        XCTAssertEqual(times, times.sorted())
        XCTAssertEqual(times.filter { $0 == date(20) }.count, 5)
        XCTAssertEqual(times.last, date(19, day: 23))
    }

    func testTotalPendingIsCappedAtSixtyEarliestFirst() async throws {
        for name in ["A", "B", "C"] {
            try makePlan(name, goal: 30, interval: 15)
        }
        clock = date(8)

        try await replan()

        XCTAssertEqual(scheduler.added.count, GtgReminders.maxPending)
        XCTAssertEqual(GtgReminders.maxPending, 60)
        let times = scheduler.added.map(\.at)
        XCTAssertEqual(times, times.sorted())
        XCTAssertEqual(times.first, date(9))
        XCTAssertEqual(times.last, date(13, 45))
    }

    func testSecondsPlanCopy() async throws {
        let plan = try makePlan("Plank", unit: .sec, perSet: 30)

        try await replan()

        XCTAssertEqual(scheduler.added.first?.body, "30 s easy hold. Not to failure.")
        XCTAssertEqual(scheduler.categories, [
            GtgReminderCategory(id: "gtg.reminder.\(plan.id.uuidString)", logTitle: "Log 30 s", snoozeTitle: "Snooze 15 min")
        ])
    }

    func testOneCategoryPerRemindedPlan() async throws {
        let pullUps = try makePlan("Pull-ups", perSet: 4)
        let dips = try makePlan("Dips", perSet: 6)
        try makePlan("Rows", remindersOn: false)

        try await replan()

        XCTAssertEqual(scheduler.categories, [
            GtgReminderCategory(id: "gtg.reminder.\(pullUps.id.uuidString)", logTitle: "Log 4", snoozeTitle: "Snooze 15 min"),
            GtgReminderCategory(id: "gtg.reminder.\(dips.id.uuidString)", logTitle: "Log 6", snoozeTitle: "Snooze 15 min"),
        ])
    }

    func testReplanLaterInTheSameIntervalGivesTheSameReminders() async throws {
        let plan = try makePlan()
        try repository.logSet(plan, value: 4, at: date(12))

        try await replan()
        let first = Set(scheduler.store.map(\.id))
        clock = date(14, 20)
        try await replan()

        XCTAssertEqual(Set(scheduler.store.map(\.id)), first)
        XCTAssertEqual(scheduler.store.map(\.at).min(), date(15))
    }

    // MARK: - Snooze across replans

    func testReplanKeepsAPendingSnooze() async throws {
        let plan = try makePlan()
        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)
        let snooze = snoozeID(plan, date(14, 25))

        clock = date(14, 12)
        try await replan()

        XCTAssertTrue(scheduler.store.contains { $0.id == snooze })
        XCTAssertFalse(scheduler.removed.contains(snooze))
    }

    func testReplanRemovesSnoozeOfPausedPlanOrPlanWithRemindersOff() async throws {
        let paused = try makePlan("Dips")
        let off = try makePlan("Rows")
        await reminders.handle(actionID: "gtg.snooze", planID: paused.id.uuidString)
        await reminders.handle(actionID: "gtg.snooze", planID: off.id.uuidString)
        paused.isActive = false
        off.remindersOn = false

        try await replan()

        XCTAssertFalse(scheduler.store.contains { $0.id.contains(".s.") })
    }

    func testReplanRemovesSnoozeWhenGoalIsMet() async throws {
        let plan = try makePlan(goal: 1)
        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)
        try repository.logSet(plan, value: 4, at: date(14, 11))
        clock = date(14, 11)

        try await replan()

        XCTAssertFalse(scheduler.store.contains { $0.id == snoozeID(plan, date(14, 25)) })
    }

    func testLogActionRemovesThePlansSnoozes() async throws {
        let plan = try makePlan()
        let other = try makePlan("Dips")
        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)
        await reminders.handle(actionID: "gtg.snooze", planID: other.id.uuidString)

        clock = date(14, 12)
        await reminders.handle(actionID: "gtg.log", planID: plan.id.uuidString)

        XCTAssertFalse(scheduler.store.contains { $0.id == snoozeID(plan, date(14, 25)) })
        XCTAssertTrue(scheduler.store.contains { $0.id == snoozeID(other, date(14, 25)) })
    }

    func testSetLoggedInTheAppAfterASnoozeRemovesItOnReplan() async throws {
        let plan = try makePlan()
        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)
        clock = date(14, 12)
        try repository.logSet(plan, value: 4, at: clock)

        try await replan()

        XCTAssertFalse(scheduler.store.contains { $0.id == snoozeID(plan, date(14, 25)) })
    }

    // MARK: - Foreground presentation

    func testForegroundPresentation() {
        XCTAssertEqual(NotificationDelegate.presentationOptions(for: "gtg.ABC.123"), [.banner, .sound])
        XCTAssertEqual(NotificationDelegate.presentationOptions(for: "gtg.ABC.s.123"), [.banner, .sound])
        XCTAssertEqual(NotificationDelegate.presentationOptions(for: "rest-timer"), [])
    }

    // MARK: - Authorization

    func testAsksForPermissionOnlyWhenUndeterminedAndAPlanReminds() async throws {
        scheduler.status = .notDetermined
        try makePlan(remindersOn: false)
        try await replan()
        XCTAssertEqual(scheduler.authorizationRequests, 0)

        try makePlan("Dips")
        try await replan()
        XCTAssertEqual(scheduler.authorizationRequests, 1)

        scheduler.status = .denied
        try await replan()
        XCTAssertEqual(scheduler.authorizationRequests, 1)
    }

    // MARK: - Actions

    func testLogActionLogsOneSetOfPerSetAndReplans() async throws {
        let plan = try makePlan(perSet: 5)
        try await replan()
        scheduler.added = []

        await reminders.handle(actionID: "gtg.log", planID: plan.id.uuidString)

        XCTAssertEqual(plan.sets.map(\.value), [5])
        XCTAssertEqual(plan.sets.first?.loggedAt, clock)
        XCTAssertEqual(scheduler.store.first?.at, date(15, 10))
        XCTAssertEqual(scheduler.store.first?.title, "Pull-ups · set 2 of 8")
        XCTAssertFalse(scheduler.added.isEmpty)
    }

    func testSnoozeAddsOneReminderFifteenMinutesFromNow() async throws {
        let plan = try makePlan()
        try repository.logSet(plan, value: 4, at: date(12))

        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)

        let at = date(14, 25)
        XCTAssertEqual(scheduler.added.first, .init(
            id: snoozeID(plan, at), at: at, title: "Pull-ups · set 2 of 8", body: "4 easy reps. Not to failure.",
            category: "gtg.reminder.\(plan.id.uuidString)", userInfo: ["planID": plan.id.uuidString]
        ))
        XCTAssertEqual(scheduler.store.filter { $0.id.contains(".s.") }.map(\.id), [snoozeID(plan, at)])
        XCTAssertFalse(scheduler.removed.contains(snoozeID(plan, at)))
        XCTAssertTrue(plan.sets.count == 1)
    }

    func testSnoozeReplansSoRemindersContinueWithoutTheApp() async throws {
        let plan = try makePlan()
        try repository.logSet(plan, value: 4, at: date(12))
        // No reminder is pending: the last one fired and the app was not opened.

        await reminders.handle(actionID: "gtg.snooze", planID: plan.id.uuidString)

        let regular = scheduler.store.filter { !$0.id.contains(".s.") }.map(\.at)
        XCTAssertEqual(regular.first, date(15))
        XCTAssertTrue(regular.contains(date(9, day: 23)))
        XCTAssertTrue(scheduler.store.contains { $0.id == snoozeID(plan, date(14, 25)) })
    }

    func testUnknownActionOrPlanDoesNothing() async throws {
        let plan = try makePlan()

        await reminders.handle(actionID: "other", planID: plan.id.uuidString)
        await reminders.handle(actionID: "gtg.log", planID: UUID().uuidString)

        XCTAssertEqual(scheduler.added, [])
        XCTAssertEqual(plan.sets.count, 0)
    }
}
