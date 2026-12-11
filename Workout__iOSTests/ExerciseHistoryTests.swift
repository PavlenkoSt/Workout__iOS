import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class ExerciseHistoryTests: XCTestCase {
    private let cal = Calendar.current

    private func day(_ ctx: ModelContext, daysAgo: Int) -> TrainingDay {
        let d = TrainingDay(date: cal.date(byAdding: .day, value: -daysAgo, to: Date().startOfDay)!)
        ctx.insert(d)
        return d
    }

    @discardableResult
    private func add(_ ctx: ModelContext, _ d: TrainingDay, _ name: String, order: Int = 0, sets: Int = 3,
                     reps: Int = 10, done: Int = 0, logs: [Int] = [], type: ExerciseType = .dynamic,
                     group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: 60,
                                  setsDone: done, trainingDay: d, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        for (i, v) in logs.enumerated() {
            ctx.insert(SetLog(index: i, value: v, loggedAt: Date(), exercise: ex))
        }
        return ex
    }

    private func ladder(_ ctx: ModelContext, _ d: TrainingDay, reps: [Int], doneCount: Int, name: String = "Pull-ups") {
        let g = UUID()
        for (i, r) in reps.enumerated() {
            add(ctx, d, name, order: i, sets: 1, reps: r, done: i < doneCount ? 1 : 0, group: g)
        }
    }

    private func card(_ ctx: ModelContext, _ name: String, reps: Int = 10, type: ExerciseType = .dynamic,
                      ladderReps: [Int]? = nil) -> WorkoutCard {
        let today = day(ctx, daysAgo: 0)
        if let lr = ladderReps { ladder(ctx, today, reps: lr, doneCount: 0, name: name) }
        else { add(ctx, today, name, reps: reps, type: type) }
        return WorkoutCard.makeCards(from: today.exercises).first!
    }

    func testNoHistoryGivesNil() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let h = ExerciseHistory.make(for: card(ctx, "Dips"), pastDays: [])
        XCTAssertNil(h.lastTime); XCTAssertNil(h.best)
    }

    func testLadderLastAndBest() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2), d3 = day(ctx, daysAgo: 3)
        ladder(ctx, d1, reps: [1, 2, 3, 4, 5], doneCount: 4)
        ladder(ctx, d2, reps: [1, 2, 3, 4, 5], doneCount: 5)
        ladder(ctx, d3, reps: [1, 2, 3, 4, 5], doneCount: 3)
        let h = ExerciseHistory.make(for: card(ctx, "Pull-ups", ladderReps: [1, 2, 3]), pastDays: [d1, d2, d3])
        XCTAssertEqual(h.lastTime, "Ladder 1 → 4")
        XCTAssertEqual(h.best, "Ladder 1 → 5")
    }

    func testLadderTiesGoToNewestDay() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2)
        ladder(ctx, d1, reps: [2, 3, 4], doneCount: 3)
        ladder(ctx, d2, reps: [1, 2, 3, 4], doneCount: 4)
        let h = ExerciseHistory.make(for: card(ctx, "Pull-ups", ladderReps: [1, 2]), pastDays: [d1, d2])
        XCTAssertEqual(h.best, "Ladder 2 → 4")
    }

    func testRepsAndSecondsDoNotMix() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1)
        add(ctx, d1, "Plank", done: 1, logs: [40], type: .staticType)
        let h = ExerciseHistory.make(for: card(ctx, "Plank"), pastDays: [d1])
        XCTAssertNil(h.lastTime)
    }

    func testLadderSkipsZeroRungDays() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2)
        ladder(ctx, d1, reps: [1, 2, 3], doneCount: 0)
        ladder(ctx, d2, reps: [1, 2, 3], doneCount: 2)
        let h = ExerciseHistory.make(for: card(ctx, "Pull-ups", ladderReps: [1, 2]), pastDays: [d1, d2])
        XCTAssertEqual(h.lastTime, "Ladder 1 → 2")
    }

    func testRepsLastAndBestFromLogs() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2)
        add(ctx, d1, "Dips", done: 3, logs: [10, 10, 8])
        add(ctx, d2, "Dips", done: 1, logs: [12])
        let h = ExerciseHistory.make(for: card(ctx, "Dips"), pastDays: [d1, d2])
        XCTAssertEqual(h.lastTime, "10 · 10 · 8")
        XCTAssertEqual(h.best, "12 reps")
    }

    func testSecondsFormat() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2)
        add(ctx, d1, "Plank", done: 3, logs: [30, 30, 25], type: .staticType)
        add(ctx, d2, "Plank", done: 1, logs: [45], type: .staticType)
        let h = ExerciseHistory.make(for: card(ctx, "Plank", reps: 30, type: .staticType), pastDays: [d1, d2])
        XCTAssertEqual(h.lastTime, "30 · 30 · 25 sec")
        XCTAssertEqual(h.best, "45 sec")
    }

    func testLegacySetsCountAtPlannedReps() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1)
        add(ctx, d1, "Dips", reps: 10, done: 3, logs: [8])
        let h = ExerciseHistory.make(for: card(ctx, "Dips"), pastDays: [d1])
        XCTAssertEqual(h.lastTime, "8 · 10 · 10")
        XCTAssertEqual(h.best, "10 reps")
    }

    func testPlainDayWithZeroSetsIsSkipped() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d2 = day(ctx, daysAgo: 2)
        add(ctx, d1, "Dips", done: 0)
        add(ctx, d2, "Dips", done: 2, logs: [9, 9])
        let h = ExerciseHistory.make(for: card(ctx, "Dips"), pastDays: [d1, d2])
        XCTAssertEqual(h.lastTime, "9 · 9")
    }

    func testNameMatchIgnoresCaseAndSpaces() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1)
        add(ctx, d1, "  dips ", done: 1, logs: [7])
        let h = ExerciseHistory.make(for: card(ctx, "Dips"), pastDays: [d1])
        XCTAssertEqual(h.lastTime, "7")
    }

    func testLadderDoesNotMatchPlainSameName() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1)
        add(ctx, d1, "Pull-ups", done: 3, logs: [5, 5, 5])
        let h = ExerciseHistory.make(for: card(ctx, "Pull-ups", ladderReps: [1, 2]), pastDays: [d1])
        XCTAssertNil(h.lastTime); XCTAssertNil(h.best)
        let plain = ExerciseHistory.make(for: card(ctx, "Pull-ups"), pastDays: [d1])
        XCTAssertEqual(plain.lastTime, "5 · 5 · 5")
    }

    func testSessionGivesNil() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1)
        add(ctx, d1, "Warmup", sets: 1, reps: 1, done: 1, type: .warmup)
        let h = ExerciseHistory.make(for: card(ctx, "Warmup", reps: 1, type: .warmup), pastDays: [d1])
        XCTAssertNil(h.lastTime); XCTAssertNil(h.best)
    }

    func testTrainingDaysBeforeExcludesToday() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let y = day(ctx, daysAgo: 1), w = day(ctx, daysAgo: 7)
        let repo = TrainingRepository(context: ctx)
        let noonToday = cal.date(byAdding: .hour, value: 12, to: Date().startOfDay)!
        let days = try repo.trainingDays(before: noonToday)
        XCTAssertEqual(days.map(\.date), [y.date, w.date])
    }

    func testTrainingDaysBeforeHonoursLimit() throws {
        let c = try TestModelContainer.make(); let ctx = c.mainContext
        let d1 = day(ctx, daysAgo: 1), d3 = day(ctx, daysAgo: 3)
        _ = day(ctx, daysAgo: 5)
        let repo = TrainingRepository(context: ctx)
        let days = try repo.trainingDays(before: Date(), limit: 2)
        XCTAssertEqual(days.map(\.date), [d1.date, d3.date])
    }
}
