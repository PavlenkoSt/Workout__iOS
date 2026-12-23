import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class HomeSummaryTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try TestModelContainer.make()
    }

    override func tearDown() async throws {
        container = nil
    }

    private func day() -> TrainingDay {
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        return day
    }

    @discardableResult
    private func add(_ day: TrainingDay, _ name: String, order: Int, sets: Int, reps: Int, rest: Int,
                     done: Int = 0, type: ExerciseType, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  setsDone: done, trainingDay: day, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        day.exercises.append(ex)
        return ex
    }

    /// The sketch day: Warmup done, Pull-ups ladder 1 → 5 (3 rungs done, rest 90), Dips 3 × 10 rest 90, Hand balance.
    private func sketchDay() -> TrainingDay {
        let d = day()
        add(d, "Warmup", order: 0, sets: 1, reps: 1, rest: 0, done: 1, type: .warmup)
        let group = UUID()
        for rung in 1...5 {
            add(d, "Pull-ups", order: rung, sets: 1, reps: rung, rest: 90, done: rung <= 3 ? 1 : 0,
                type: .dynamic, group: group)
        }
        add(d, "Dips", order: 6, sets: 3, reps: 10, rest: 90, type: .dynamic)
        add(d, "Hand balance", order: 7, sets: 1, reps: 1, rest: 0, type: .handBalanceSession)
        return d
    }

    // MARK: estimatedMinutes

    func testEstimateOfSketchDayIs35() {
        // Sessions 2 × 10 min; ladder 15 reps × 3 s + 5 × 90 s; dips 3 × (30 + 90) s = 14.25 min → 34.25 → 35.
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: sketchDay().exercises), 35)
    }

    func testEstimateOfEmptyDayIsZero() {
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: []), 0)
    }

    func testEstimateIsAtLeastFive() {
        let d = day()
        add(d, "Push-ups", order: 0, sets: 1, reps: 1, rest: 0, type: .dynamic)
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: d.exercises), 5)
    }

    func testSecondsExerciseUsesRepsAsSeconds() {
        // 3 × (45 + 60) s = 5.25 min → 5. With reps × 3 s it would be 9.75 → 10.
        let d = day()
        add(d, "Plank", order: 0, sets: 3, reps: 45, rest: 60, type: .staticType)
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: d.exercises), 5)
    }

    func testEachSessionAddsTenMinutes() {
        let d = day()
        add(d, "Warmup", order: 0, sets: 1, reps: 1, rest: 0, type: .warmup)
        add(d, "simple_exercise", order: 1, sets: 1, reps: 1, rest: 1, type: .flexibilitySession)
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: d.exercises), 20)
    }

    func testEstimateRoundsToNearestFive() {
        let d = day()
        // 1 × (0 + 450) s = 7.5 min → 10.
        add(d, "Hang", order: 0, sets: 1, reps: 0, rest: 450, type: .dynamic)
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: d.exercises), 10)
        // + 1 × (0 + 270) s: 12 min → 10.
        add(d, "Hang", order: 1, sets: 1, reps: 0, rest: 270, type: .dynamic)
        XCTAssertEqual(HomeSummary.estimatedMinutes(for: d.exercises), 10)
    }

    // MARK: Row text

    func testDaySummaryCountsALadderAsOneExercise() {
        XCTAssertEqual(HomeSummary.daySummary(for: sketchDay().exercises), "4 exercises · about 35 min")
    }

    func testDaySummarySingular() {
        let d = day()
        add(d, "Dips", order: 0, sets: 3, reps: 10, rest: 90, type: .dynamic)
        XCTAssertEqual(HomeSummary.daySummary(for: d.exercises), "1 exercise · about 5 min")
    }

    func testStructureAndStatusLinesMatchTheSketch() {
        let cards = WorkoutCard.makeCards(from: sketchDay().exercises)
        XCTAssertEqual(cards.map(HomeSummary.structureLine(for:)),
                       ["Session", "Ladder 1 → 5 · 6 of 15 reps", "3 × 10 · rest 90 s", "Session"])
        XCTAssertEqual(cards.map(HomeSummary.statusText(for:)),
                       ["Done", "3 of 5 rungs", "0 of 3 sets", "Not started"])
    }

    func testSessionTitleDropsRepeatedSessionWord() {
        let d = day()
        let stored = add(d, "Hand balance session", order: 0, sets: 1, reps: 1, rest: 0,
                         type: .handBalanceSession)
        add(d, "Flexibility session", order: 1, sets: 1, reps: 1, rest: 0, type: .flexibilitySession)
        add(d, "Warmup", order: 2, sets: 1, reps: 1, rest: 0, type: .warmup)
        add(d, "Long session", order: 3, sets: 3, reps: 10, rest: 90, type: .dynamic)
        let cards = WorkoutCard.makeCards(from: d.exercises.sorted { $0.order < $1.order })
        XCTAssertEqual(cards.map(HomeSummary.displayTitle(for:)),
                       ["Hand balance", "Flexibility", "Warm-up", "Long session"])
        // Display only: the stored name and the card title are unchanged.
        XCTAssertEqual(stored.name, "Hand balance session")
        XCTAssertEqual(cards[0].title, "Hand balance session")
        // Case-insensitive; a name that is only the word stays; other structure lines keep it.
        XCTAssertEqual(HomeSummary.displayTitle(name: "Core SESSION", structureLine: "Session"), "Core")
        XCTAssertEqual(HomeSummary.displayTitle(name: "Session", structureLine: "Session"), "Session")
        XCTAssertEqual(HomeSummary.displayTitle(name: "Long session", structureLine: "3 × 10"),
                       "Long session")
    }

    func testSecondsStructureLineAndNoRest() {
        let d = day()
        add(d, "Plank", order: 0, sets: 3, reps: 45, rest: 60, type: .staticType)
        add(d, "Dips", order: 1, sets: 2, reps: 8, rest: 0, type: .dynamic)
        let cards = WorkoutCard.makeCards(from: d.exercises)
        XCTAssertEqual(cards.map(HomeSummary.structureLine(for:)), ["3 × 45 s · rest 60 s", "2 × 8"])
    }

    func testCompleteCardSaysDone() {
        let d = day()
        add(d, "Dips", order: 0, sets: 3, reps: 10, rest: 90, done: 3, type: .dynamic)
        let card = WorkoutCard.makeCards(from: d.exercises)[0]
        XCTAssertEqual(HomeSummary.statusText(for: card), "Done")
    }

    // MARK: Week marks

    func testDayMark() {
        let today = Date().startOfDay
        func dayAt(_ offset: Int) -> TrainingDay {
            let d = TrainingDay(date: today.addingTimeInterval(Double(offset) * 86_400)); ctx.insert(d); return d
        }

        let done = dayAt(-1)
        add(done, "Dips", order: 0, sets: 2, reps: 10, rest: 90, done: 2, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: done, today: today), .completed)

        let doneToday = dayAt(0)
        add(doneToday, "Dips", order: 0, sets: 1, reps: 10, rest: 90, done: 1, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: doneToday, today: today), .completed)

        let partlyPast = dayAt(-2)
        add(partlyPast, "Dips", order: 0, sets: 2, reps: 10, rest: 90, done: 1, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: partlyPast, today: today), .incomplete)

        let missedPast = dayAt(-3)
        add(missedPast, "Dips", order: 0, sets: 2, reps: 10, rest: 90, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: missedPast, today: today), .incomplete)

        let future = dayAt(2)
        add(future, "Dips", order: 0, sets: 2, reps: 10, rest: 90, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: future, today: today), .pending)

        let empty = dayAt(-4)
        XCTAssertNil(HomeSummary.dayMark(for: empty, today: today))
    }

    func testTodayInProgressIsPending() {
        let d = day()
        add(d, "Dips", order: 0, sets: 3, reps: 10, rest: 90, done: 1, type: .dynamic)
        XCTAssertEqual(HomeSummary.dayMark(for: d, today: Date().startOfDay.addingTimeInterval(3_600)), .pending)
    }

    // MARK: Row actions on a ladder

    func testLadderRowActionsTargetTheCurrentRung() {
        let cards = WorkoutCard.makeCards(from: sketchDay().exercises)
        let ladder = cards[1]
        XCTAssertEqual(HomeSummary.exerciseToLog(in: ladder)?.reps, 4)
        XCTAssertEqual(HomeSummary.exerciseToUndo(in: ladder)?.reps, 3)
        XCTAssertEqual(HomeSummary.exerciseToEdit(in: ladder)?.reps, 4)
    }

    func testFinishedLadderEditsFirstRungAndCannotLog() {
        let d = day()
        let group = UUID()
        for rung in 1...3 {
            add(d, "Dips", order: rung - 1, sets: 1, reps: rung, rest: 60, done: 1, type: .dynamic, group: group)
        }
        let ladder = WorkoutCard.makeCards(from: d.exercises)[0]
        XCTAssertNil(HomeSummary.exerciseToLog(in: ladder))
        XCTAssertEqual(HomeSummary.exerciseToEdit(in: ladder)?.reps, 1)
        XCTAssertEqual(HomeSummary.exerciseToUndo(in: ladder)?.reps, 3)
    }

    func testFreshCardHasNothingToUndo() {
        let d = day()
        add(d, "Dips", order: 0, sets: 3, reps: 10, rest: 90, type: .dynamic)
        XCTAssertNil(HomeSummary.exerciseToUndo(in: WorkoutCard.makeCards(from: d.exercises)[0]))
    }

    func testLadderStatusCountsRungsNotSets() {
        let d = day()
        let group = UUID()
        // Rung 1: 2 sets, both done. Rung 2: 2 sets, 1 done. Rung 3: not started.
        add(d, "Pull-ups", order: 0, sets: 2, reps: 1, rest: 60, done: 2, type: .dynamic, group: group)
        add(d, "Pull-ups", order: 1, sets: 2, reps: 2, rest: 60, done: 1, type: .dynamic, group: group)
        add(d, "Pull-ups", order: 2, sets: 2, reps: 3, rest: 60, type: .dynamic, group: group)
        let ladder = WorkoutCard.makeCards(from: d.exercises)[0]
        XCTAssertEqual(HomeSummary.statusText(for: ladder), "1 of 3 rungs")
    }

    // MARK: - Deleted rows (Delete training day)

    func testLiveKeepsRowsOfAnExistingDay() throws {
        let d = sketchDay()
        try ctx.save()
        XCTAssertTrue(HomeLive.day(d) === d)
        XCTAssertEqual(HomeLive.exercises(of: d).count, d.exercises.count)
    }

    func testLiveDropsADeletedDayAndItsRows() throws {
        let d = sketchDay()
        try ctx.save()
        let rows = d.exercises
        rows.forEach(ctx.delete)
        ctx.delete(d)
        // Before the save: marked deleted.
        XCTAssertNil(HomeLive.day(d))
        XCTAssertTrue(HomeLive.exercises(rows).isEmpty)
        try ctx.save()
        // After the save: detached. Reading their attributes would trap.
        XCTAssertNil(HomeLive.day(d))
        XCTAssertTrue(HomeLive.exercises(rows).isEmpty)
        XCTAssertTrue(HomeLive.exercises(of: d).isEmpty)
    }

    func testLiveDropsOneDeletedRowOnly() throws {
        let d = sketchDay()
        try ctx.save()
        let gone = d.exercises.sorted { $0.order < $1.order }.last!
        ctx.delete(gone)
        try ctx.save()
        XCTAssertFalse(HomeLive.exercises(of: d).contains { $0 === gone })
        XCTAssertNotNil(HomeLive.day(d))
    }
}
