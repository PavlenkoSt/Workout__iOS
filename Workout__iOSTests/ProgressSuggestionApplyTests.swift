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

    func test_applyLadder_appendsRungAfterLastAndShiftsLaterOrders() throws {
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
        let d0 = day(0)
        let ex = add(d0, sets: 3, reps: 10)
        vm.apply(.reps(11), to: cards(d0)[0])
        XCTAssertEqual(ex.reps, 11)
        XCTAssertEqual(ex.sets, 3)
        XCTAssertFalse(ctx.hasChanges)
    }

    func test_applyHold_setsSecondsPlusFive() {
        let d0 = day(0)
        let ex = add(d0, "Plank", sets: 3, reps: 30, type: .staticType)
        vm.apply(.hold(seconds: 35), to: cards(d0)[0])
        XCTAssertEqual(ex.reps, 35)
        XCTAssertFalse(ctx.hasChanges)
    }
}
