import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class ProgressSuggestionApplyTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }
    private var vm: TrainingViewModel!

    override func setUp() async throws {
        container = try TestModelContainer.make()
        vm = TrainingViewModel(repository: TrainingRepository(context: ctx),
                               presetsRepository: PresetsRepository(context: ctx))
    }

    private func day(_ daysAgo: Int) -> TrainingDay {
        let d = TrainingDay(date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date().startOfDay)!)
        ctx.insert(d)
        return d
    }

    @discardableResult
    private func add(_ d: TrainingDay, _ name: String = "Dips", order: Int = 0, sets: Int = 3, reps: Int = 10,
                     rest: Int = 60, done: Int = 0, type: ExerciseType = .dynamic,
                     group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  setsDone: done, trainingDay: d, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        return ex
    }

    @discardableResult
    private func ladder(_ d: TrainingDay, _ rungs: [Int], done: Bool, order: Int = 0,
                        group: UUID = UUID()) -> [TrainingExercise] {
        rungs.enumerated().map { i, r in
            add(d, "Pull-ups", order: order + i, sets: 1, reps: r, rest: 90, done: done ? 1 : 0, group: group)
        }
    }

    private func cards(_ d: TrainingDay) -> [WorkoutCard] { WorkoutCard.makeCards(from: d.exercises) }

    // MARK: - suggestions(for:)

    func test_suggestions_pastDay_empty() {
        let d1 = day(1), d2 = day(2), d3 = day(3)
        ladder(d1, [1, 2, 3], done: false)
        ladder(d2, [1, 2, 3], done: true)
        ladder(d3, [1, 2, 3], done: true)
        XCTAssertTrue(vm.suggestions(for: d1).isEmpty)
    }

    func test_suggestions_startedCard_skipped() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        let rungs = ladder(d0, [1, 2, 3], done: false)
        rungs[0].setsDone = 1
        ladder(d1, [1, 2, 3], done: true)
        ladder(d2, [1, 2, 3], done: true)
        XCTAssertTrue(vm.suggestions(for: d0).isEmpty)
    }

    func test_suggestions_todayCleanHistory_returnsCardSuggestion() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, "Warmup", order: 0, sets: 1, reps: 1, type: .warmup)
        ladder(d0, [1, 2, 3], done: false, order: 1)
        add(d0, "Plank", order: 4, sets: 3, reps: 30, type: .staticType)
        ladder(d1, [1, 2, 3], done: true)
        ladder(d2, [1, 2, 3], done: true)
        let ladderCard = cards(d0)[1]

        let result = vm.suggestions(for: d0)

        XCTAssertEqual(result, [ladderCard.id: .ladder(from: 1, to: 4, step: 1)])
    }

    // MARK: - apply

    /// Two clean past days, so `apply` agrees with the current suggestion.
    private func history(_ build: (TrainingDay) -> Void) {
        build(day(1))
        build(day(2))
    }

    func test_applyLadder_appendsRungAfterLastAndShiftsLaterOrders() throws {
        history { ladder($0, [1, 2, 3, 4, 5], done: true) }
        let d0 = day(0)
        let group = UUID()
        add(d0, "Warmup", order: 0, sets: 1, reps: 1, type: .warmup)
        ladder(d0, [1, 2, 3, 4, 5], done: false, order: 1, group: group)
        let dips = add(d0, "Dips", order: 6)
        let card = cards(d0)[1]

        vm.apply(.ladder(from: 1, to: 6, step: 1), to: card)

        let rung = try XCTUnwrap(d0.exercises.first { $0.order == 6 })
        XCTAssertEqual(rung.reps, 6)
        XCTAssertEqual(rung.sets, 1)
        XCTAssertEqual(rung.ladderGroupID, group)
        XCTAssertEqual(rung.rest, 90)
        XCTAssertEqual(rung.name, "Pull-ups")
        XCTAssertEqual(rung.type, .dynamic)
        XCTAssertEqual(dips.order, 7)
        let orders = d0.exercises.map(\.order)
        XCTAssertEqual(Set(orders).count, orders.count)
        XCTAssertEqual(cards(d0)[1].exercises.map(\.reps), [1, 2, 3, 4, 5, 6])
        XCTAssertFalse(ctx.hasChanges, "apply saves")
    }

    func test_applyReps_setsRepsPlusOne() {
        history { add($0, sets: 3, reps: 10, done: 3) }
        let d0 = day(0)
        let ex = add(d0, sets: 3, reps: 10)
        vm.apply(.reps(11), to: cards(d0)[0])
        XCTAssertEqual(ex.reps, 11)
        XCTAssertEqual(ex.sets, 3)
        XCTAssertFalse(ctx.hasChanges)
    }

    func test_applyHold_setsSecondsPlusFive() {
        history { add($0, "Plank", sets: 3, reps: 30, done: 3, type: .staticType) }
        let d0 = day(0)
        let ex = add(d0, "Plank", sets: 3, reps: 30, type: .staticType)
        vm.apply(.hold(seconds: 35), to: cards(d0)[0])
        XCTAssertEqual(ex.reps, 35)
        XCTAssertFalse(ctx.hasChanges)
    }

    /// A sync merge can leave two exercises on one order. The new rung must still join the ladder.
    func test_applyLadder_sharedOrder_keepsOneLadderCardWithUniqueOrders() throws {
        history { ladder($0, [1, 2, 3], done: true) }
        let d0 = day(0)
        let group = UUID()
        ladder(d0, [1, 2, 3], done: false, order: 0, group: group)
        let dips = add(d0, "Dips", order: 2) // same order as the last rung
        let before = cards(d0)
        XCTAssertEqual(before.count, 2)
        XCTAssertEqual(before[0].exercises.map(\.reps), [1, 2, 3], "precondition: ladder first")

        vm.apply(.ladder(from: 1, to: 4, step: 1), to: before[0])

        let after = cards(d0)
        XCTAssertEqual(after.count, 2)
        XCTAssertEqual(after[0].exercises.map(\.reps), [1, 2, 3, 4])
        XCTAssertTrue(after[0].exercises.allSatisfy { $0.ladderGroupID == group })
        XCTAssertEqual(after[1].exercises, [dips])
        let orders = d0.exercises.map(\.order)
        XCTAssertEqual(Set(orders).count, orders.count)
        XCTAssertEqual(orders.sorted(), Array(0..<orders.count))
    }

    func test_apply_staleSuggestion_changesNothing() {
        history { ladder($0, [1, 2, 3], done: true) }
        let d0 = day(0)
        let rungs = ladder(d0, [1, 2, 3], done: false)
        let card = cards(d0)[0]
        let suggestion = vm.suggestions(for: d0)[card.id]
        XCTAssertEqual(suggestion, .ladder(from: 1, to: 4, step: 1))
        // The plan changed after the chip was computed.
        rungs[2].reps = 5

        vm.apply(suggestion!, to: card)

        XCTAssertEqual(d0.exercises.count, 3)
        XCTAssertEqual(cards(d0)[0].exercises.map(\.reps), [1, 2, 5])
    }

    func test_apply_staleReps_changesNothing() {
        history { add($0, sets: 3, reps: 10, done: 3) }
        let d0 = day(0)
        let ex = add(d0, sets: 3, reps: 10)
        let card = cards(d0)[0]
        ex.name = "Push-ups" // renamed in the edit sheet

        vm.apply(.reps(11), to: card)

        XCTAssertEqual(ex.reps, 10)
    }

    /// Same as the shared-order test, but Dips is inserted before the rungs.
    func test_applyLadder_sharedOrder_dipsInsertedFirst_keepsOneLadderCard() throws {
        history { ladder($0, [1, 2, 3], done: true) }
        let d0 = day(0)
        let group = UUID()
        let dips = add(d0, "Dips", order: 2)
        ladder(d0, [1, 2, 3], done: false, order: 0, group: group)
        let before = cards(d0)
        XCTAssertEqual(before.count, 2)
        XCTAssertEqual(before[0].exercises.map(\.reps), [1, 2, 3])

        vm.apply(.ladder(from: 1, to: 4, step: 1), to: before[0])

        let after = cards(d0)
        XCTAssertEqual(after.count, 2)
        XCTAssertEqual(after[0].exercises.map(\.reps), [1, 2, 3, 4])
        XCTAssertEqual(after[1].exercises, [dips])
        XCTAssertEqual(d0.exercises.map(\.order).sorted(), Array(0..<5))
    }

    // MARK: - Edit sheet

    func test_exerciseSheet_carriesTheEditedExercise() {
        let d0 = day(0)
        let dips = add(d0, "Dips", sets: 3, reps: 10, rest: 90)
        let fields = HomeContent.editFields(for: dips)
        XCTAssertEqual(fields?.name, "Dips")
        XCTAssertEqual(fields?.reps, 10)
        XCTAssertEqual(fields?.sets, 3)
        XCTAssertEqual(fields?.rest, 90)
        XCTAssertNil(HomeContent.editFields(for: nil))
        XCTAssertNotEqual(HomeSheetType.exercise(editing: dips).id, HomeSheetType.exercise(editing: nil).id)
    }
}
