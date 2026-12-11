import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class TrainingStatisticsTests: XCTestCase {
    private func makeContext() throws -> (ModelContainer, ModelContext, TrainingDay) {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        return (container, ctx, day)
    }

    @discardableResult
    private func add(_ ctx: ModelContext, _ day: TrainingDay, _ name: String, order: Int,
                     sets: Int = 3, reps: Int = 10, done: Int = 0,
                     type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: 60,
                                  setsDone: done, trainingDay: day, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        return ex
    }

    private func ladder(_ ctx: ModelContext, _ day: TrainingDay) -> [TrainingExercise] {
        let group = UUID()
        return [(1, 1), (2, 1), (3, 0)].enumerated().map { i, rung in
            add(ctx, day, "Pull-ups", order: i, sets: 1, reps: rung.0, done: rung.1, group: group)
        }
    }

    func testLadderIsOneRow() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let rows = TrainingStatistics.rows(for: ladder(ctx, day))
        XCTAssertEqual(rows, [StatisticsRow(title: "Pull-ups", done: 3, planned: 6, unit: "reps")])
    }

    func testStaticExerciseUsesSeconds() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let plank = add(ctx, day, "Plank", order: 0, sets: 3, reps: 45, done: 1, type: .staticType)
        XCTAssertEqual(TrainingStatistics.rows(for: [plank]),
                       [StatisticsRow(title: "Plank", done: 45, planned: 135, unit: "sec")])
    }

    func testSessionsAreExcluded() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let warm = add(ctx, day, "x", order: 0, sets: 1, reps: 1, type: .warmup)
        let flex = add(ctx, day, "x", order: 1, sets: 1, reps: 1, type: .flexibilitySession)
        XCTAssertTrue(TrainingStatistics.rows(for: [warm, flex]).isEmpty)
    }

    func testTotalsSumOnlyRepsRows() throws {
        let (c, ctx, day) = try makeContext()
        defer { withExtendedLifetime(c) {} }
        let rungs = ladder(ctx, day)
        let dips = add(ctx, day, "Dips", order: 3, sets: 3, reps: 10, done: 1)
        let plank = add(ctx, day, "Plank", order: 4, sets: 3, reps: 45, done: 1, type: .staticType)
        let rows = TrainingStatistics.rows(for: rungs + [dips, plank])
        XCTAssertEqual(rows.count, 3)
        let totals = TrainingStatistics.totals(for: rows)
        XCTAssertEqual(totals.done, 13)
        XCTAssertEqual(totals.planned, 36)
    }
}
