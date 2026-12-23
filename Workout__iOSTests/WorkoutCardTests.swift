import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class WorkoutCardTests: XCTestCase {
    private func makeContext() throws -> (ModelContainer, ModelContext, TrainingDay) {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        return (container, ctx, day)
    }

    @discardableResult
    private func add(_ ctx: ModelContext, _ day: TrainingDay, _ name: String, order: Int,
                     sets: Int = 3, reps: Int = 10, rest: Int = 60, done: Int = 0,
                     type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  setsDone: done, trainingDay: day, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        return ex
    }

    private func rungs(_ ctx: ModelContext, _ day: TrainingDay, reps: [Int], group: UUID,
                       startOrder: Int = 0, name: String = "Pull-ups") -> [TrainingExercise] {
        reps.enumerated().map { i, r in
            add(ctx, day, name, order: startOrder + i, sets: 1, reps: r, rest: 90, type: .dynamic, group: group)
        }
    }

    func testLadderRungsGroupIntoOneCard() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let warm = add(ctx, day, "x", order: 0, sets: 1, reps: 1, type: .warmup)
        let r = rungs(ctx, day, reps: [1, 2, 3, 4, 5], group: UUID(), startOrder: 1)
        let dips = add(ctx, day, "Dips", order: 6)
        let cards = WorkoutCard.makeCards(from: [dips] + r.reversed() + [warm])
        XCTAssertEqual(cards.count, 3)
        XCTAssertEqual(cards[1].steps.map(\.target), [1, 2, 3, 4, 5])
        XCTAssertEqual(cards[1].summary, "Ladder 1 → 5")
        XCTAssertTrue(cards[1].isLadder)
        XCTAssertEqual(cards[2].summary, "3 × 10")
    }

    func testTwoLaddersSameNameStaySeparate() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let a = rungs(ctx, day, reps: [1, 2], group: UUID(), startOrder: 0)
        let b = rungs(ctx, day, reps: [1, 2], group: UUID(), startOrder: 2)
        let cards = WorkoutCard.makeCards(from: a + b)
        XCTAssertEqual(cards.count, 2)
        XCTAssertTrue(cards.allSatisfy { $0.isLadder })
    }

    func testDescendingLadderKeepsOrder() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let r = rungs(ctx, day, reps: [5, 3, 1], group: UUID())
        let card = WorkoutCard.makeCards(from: r)[0]
        XCTAssertEqual(card.steps.map(\.target), [5, 3, 1])
        XCTAssertEqual(card.summary, "Ladder 5 → 1")
    }

    func testCurrentStepIsFirstNotDone() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let r = rungs(ctx, day, reps: [1, 2, 3, 4, 5], group: UUID())
        let repo = TrainingRepository(context: ctx)
        for i in 0..<3 { try repo.logSet(for: r[i], value: r[i].reps) }
        let card = WorkoutCard.makeCards(from: r)[0]
        XCTAssertEqual(card.currentStep?.target, 4)
        XCTAssertEqual(card.doneTotal, 6)
        XCTAssertEqual(card.plannedTotal, 15)
        XCTAssertFalse(card.isComplete)
    }

    func testCompleteWhenSetsReducedBelowDone() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let ex = add(ctx, day, "Push-ups", order: 0, sets: 2, done: 3)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertTrue(card.isComplete)
        XCTAssertNil(card.currentStep)
        XCTAssertEqual(card.steps.count, 2)
        XCTAssertTrue(card.steps.allSatisfy(\.isDone))
    }

    func testLegacyDoneSetsCountAtPlannedReps() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let ex = add(ctx, day, "Push-ups", order: 0, sets: 3, reps: 10, done: 2)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(card.doneTotal, 20)
        XCTAssertEqual(card.plannedTotal, 30)
    }

    func testLoggedValuesOverridePlannedReps() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let ex = add(ctx, day, "Push-ups", order: 0, sets: 3, reps: 10)
        let repo = TrainingRepository(context: ctx)
        try repo.logSet(for: ex, value: 8)
        try repo.logSet(for: ex, value: 7)
        XCTAssertEqual(WorkoutCard.makeCards(from: [ex])[0].doneTotal, 15)
    }

    func testSessionKindHasNoRest() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let ex = add(ctx, day, "x", order: 0, sets: 1, reps: 1, rest: 45, type: .warmup)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(card.kind, .session)
        XCTAssertEqual(card.restSeconds, 0)
        XCTAssertEqual(card.summary, "")
        XCTAssertEqual(card.title, "Warm-up")
    }

    func testStaticIsSeconds() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let ex = add(ctx, day, "Plank", order: 0, sets: 2, reps: 30, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(card.kind, .seconds)
        XCTAssertEqual(card.steps.first?.target, 30)
    }

    // MARK: - Equal orders (sync merge)

    func test_makeCards_reversedInput_sameCardsAndIDs() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let warm = add(ctx, day, "Warmup", order: 0, sets: 1, reps: 1, type: .warmup)
        let r = rungs(ctx, day, reps: [1, 2, 3], group: UUID(), startOrder: 1)
        let dips = add(ctx, day, "Dips", order: 3) // same order as the last rung
        let plank = add(ctx, day, "Plank", order: 3, reps: 30, type: .staticType)
        let input = [warm] + r + [dips, plank]

        let forward = WorkoutCard.makeCards(from: input)
        let backward = WorkoutCard.makeCards(from: input.reversed())

        XCTAssertEqual(forward.map(\.id), backward.map(\.id))
        XCTAssertEqual(forward.map { $0.exercises.map(\.persistentModelID) },
                       backward.map { $0.exercises.map(\.persistentModelID) })
    }

    func test_makeCards_rungSharingOrder_staysInOneLadderCard() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let group = UUID()
        let r = rungs(ctx, day, reps: [1, 2, 3], group: group)
        // Sorts before "Pull-ups" on equal order, so it would sit between the rungs.
        let abs = add(ctx, day, "Abs", order: 1)

        for input in [r + [abs], [abs] + r.reversed()] {
            let cards = WorkoutCard.makeCards(from: input)
            XCTAssertEqual(cards.count, 2)
            XCTAssertEqual(cards[0].exercises, r, "the ladder is one card, at its first rung")
            XCTAssertTrue(cards[0].isLadder)
            XCTAssertEqual(cards[1].exercises, [abs])
        }
    }
}
