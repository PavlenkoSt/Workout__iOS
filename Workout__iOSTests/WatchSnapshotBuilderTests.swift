import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class WatchSnapshotBuilderTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext!

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 2026-12-23 10:00 UTC.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 10))!
    }

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
        ctx = container.mainContext
    }

    private func day(_ offset: Int) -> TrainingDay {
        let start = calendar.startOfDay(for: now)
        let day = TrainingDay(date: calendar.date(byAdding: .day, value: offset, to: start)!)
        ctx.insert(day)
        return day
    }

    @discardableResult
    private func add(_ day: TrainingDay, _ name: String, order: Int = 0, sets: Int = 3, reps: Int = 10,
                     rest: Int = 90, type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  trainingDay: day, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        return ex
    }

    private func make(days: [TrainingDay], plans: [GtgPlan] = [], isPro: Bool = true) -> WatchSnapshot {
        WatchSnapshotBuilder.make(days: days, gtgPlans: plans, isPro: isPro, now: now, calendar: calendar)
    }

    func test_keepsTodayThroughTodayPlusSix_sortedByDate() throws {
        let days = [7, 3, -1, 0, 6].map { offset -> TrainingDay in
            let d = day(offset)
            add(d, "Dips")
            return d
        }
        try ctx.save()
        let snapshot = make(days: days)
        XCTAssertEqual(snapshot.days.map(\.dayKey), ["2026-12-23", "2026-12-26", "2026-12-29"])
        XCTAssertEqual(snapshot.days[0].dayKey, HealthWorkoutPlanner.dayKey(for: now, calendar: calendar))
    }

    func test_cardOrderMatchesMakeCards_andLadderStepsInRungOrder() throws {
        let d = day(0)
        let group = UUID()
        add(d, "Squats", order: 2)
        add(d, "Pull-ups", order: 1, sets: 1, reps: 1, group: group)
        add(d, "Pull-ups", order: 1, sets: 1, reps: 2, group: group)
        add(d, "Warm-up", order: 0, sets: 1, reps: 5, type: .warmup)
        try ctx.save()
        let expected = WorkoutCard.makeCards(from: d.exercises)
        let cards = make(days: [d]).days[0].cards
        XCTAssertEqual(cards.map(\.title), expected.map(\.title))
        XCTAssertEqual(cards.map(\.id), expected.map { WatchIDs.string(for: $0.id) })
        let ladder = try XCTUnwrap(cards.first { $0.isLadder })
        XCTAssertEqual(ladder.steps.map(\.target), [1, 2])
        XCTAssertEqual(cards.first { $0.title == "Warm-up" }?.kind, .session)
        XCTAssertEqual(cards.first { $0.title == "Warm-up" }?.steps.map(\.target), [1])
    }

    func test_stepIDsRoundTripToTheSameExercise() throws {
        let d = day(0)
        let ex = add(d, "Dips")
        try ctx.save()
        let step = try XCTUnwrap(make(days: [d]).days[0].cards[0].steps.first)
        let id = try XCTUnwrap(WatchIDs.identifier(from: step.exerciseID))
        XCTAssertEqual(id, ex.persistentModelID)
        XCTAssertEqual(WatchIDs.string(for: ex.persistentModelID), step.exerciseID)
    }

    func test_doneStepsCarryLoggedValues() throws {
        let d = day(0)
        let ex = add(d, "Plank", sets: 3, reps: 30, rest: 60, type: .staticType)
        try ctx.save()
        let repository = TrainingRepository(context: ctx)
        try repository.logSet(for: ex, value: 42)
        let card = make(days: [d]).days[0].cards[0]
        XCTAssertEqual(card.kind, .seconds)
        XCTAssertEqual(card.restSeconds, 60)
        XCTAssertEqual(card.steps.map(\.stepIndex), [0, 1, 2])
        XCTAssertEqual(card.steps.map(\.isDone), [true, false, false])
        XCTAssertEqual(card.steps.map(\.loggedValue), [42, nil, nil])
        XCTAssertEqual(card.steps.map(\.target), [30, 30, 30])
    }

    func test_gtgPlans_activeOnly_withTodayTotalAndGoal() throws {
        let active = GtgPlan(name: "Push-ups", unit: .reps, perSet: 5, setsGoal: 8, order: 1)
        let hold = GtgPlan(name: "L-sit", unit: .sec, perSet: 15, setsGoal: 4, order: 0)
        let paused = GtgPlan(name: "Dips", unit: .reps, perSet: 4, isActive: false)
        [active, hold, paused].forEach(ctx.insert)
        let repository = GtgRepository(context: ctx)
        try repository.logSet(active, value: 5, at: now.addingTimeInterval(-3600))
        try repository.logSet(active, value: 6, at: now)
        try repository.logSet(active, value: 9, at: now.addingTimeInterval(-86_400))
        let plans = make(days: [], plans: [active, paused, hold]).gtgPlans
        XCTAssertEqual(plans.map(\.name), ["L-sit", "Push-ups"])
        XCTAssertEqual(plans[1].id, active.id.uuidString)
        XCTAssertEqual(plans[1].todayTotal, 11)
        XCTAssertEqual(plans[1].goal, 40)
        XCTAssertEqual(plans[1].setsToday, 2)
        XCTAssertEqual(plans[1].setsGoal, 8)
        XCTAssertEqual(plans[0].setsToday, 0)
        XCTAssertEqual(plans[0].setsGoal, 4)
        XCTAssertEqual(plans[1].perSet, 5)
        XCTAssertEqual(plans.map(\.unitLabel), ["s", "reps"])
    }

    func test_copiesIsProAndGeneratedAt() {
        XCTAssertFalse(make(days: [], isPro: false).isPro)
        XCTAssertTrue(make(days: [], isPro: true).isPro)
        XCTAssertEqual(make(days: []).generatedAt, now)
    }

    func test_appliedEventIDs_goIntoTheSnapshot() {
        let ids = [UUID(), UUID()]
        let snapshot = WatchSnapshotBuilder.make(days: [], gtgPlans: [], isPro: true, now: now, calendar: calendar,
                                                 appliedEventIDs: ids)
        XCTAssertEqual(snapshot.appliedEventIDs, ids)
    }

    // MARK: Temporary ids

    func test_unsavedExercise_leavesItsCardOut_untilSaved() throws {
        let d = day(0)
        add(d, "Dips", order: 0)
        try ctx.save()
        add(d, "Rows", order: 1)
        XCTAssertEqual(make(days: [d]).days.first?.cards.map(\.title), ["Dips"],
                       "A temporary id would never match the saved row")
        try ctx.save()
        XCTAssertEqual(make(days: [d]).days.first?.cards.map(\.title), ["Dips", "Rows"])
    }

    // MARK: Payload size

    /// A full week: each day 3 exercises × 5 sets and a 10-rung ladder (25 steps), real encoded ids,
    /// some sets logged, and GtG plans. The application context must stay well below the WatchConnectivity limit.
    func test_fullWeekWithRealIDs_encodesBelow50KB() throws {
        let days = (0..<7).map { offset -> TrainingDay in
            let d = day(offset)
            for index in 0..<3 {
                let ex = add(d, "Exercise \(index) with a long enough name", order: index, sets: 5, reps: 12)
                if offset == 0 { ex.setsDone = 3 }
            }
            let group = UUID()
            for rung in 1...10 {
                add(d, "Push-up ladder", order: 3, sets: 1, reps: rung, group: group)
            }
            return d
        }
        let plans = (0..<4).map { GtgPlan(name: "Plan \($0)", unit: .reps, perSet: 5, setsGoal: 8, order: $0) }
        plans.forEach(ctx.insert)
        try ctx.save()

        let snapshot = WatchSnapshotBuilder.make(days: days, gtgPlans: plans, isPro: true, now: now, calendar: calendar,
                                                 appliedEventIDs: (0..<100).map { _ in UUID() })
        XCTAssertEqual(snapshot.days.count, 7)
        XCTAssertEqual(snapshot.days.map { $0.cards.flatMap(\.steps).count }, Array(repeating: 25, count: 7))
        let context = try snapshot.context()
        let payload = try XCTUnwrap(context["snapshot"] as? Data)
        XCTAssertLessThan(payload.count, 50_000)
        XCTAssertEqual(try WatchSnapshot(context: context), snapshot)
    }
}
