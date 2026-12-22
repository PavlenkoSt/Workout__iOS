import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class WorkoutViewModelTests: XCTestCase {
    private let clock = Date(timeIntervalSince1970: 1_000_000)

    private struct Env {
        let container: ModelContainer
        let ctx: ModelContext
        let day: TrainingDay
        let vm: WorkoutViewModel
        let timer: RestTimer
        let notifier: FakeNotifier
    }

    private func makeEnv() throws -> Env {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay)
        ctx.insert(day)
        let clockValue = clock
        let notifier = FakeNotifier()
        let timer = RestTimer(defaults: UserDefaults(suiteName: UUID().uuidString)!,
                              notifier: notifier, now: { clockValue })
        let vm = WorkoutViewModel(repository: TrainingRepository(context: ctx), restTimer: timer)
        return Env(container: container, ctx: ctx, day: day, vm: vm, timer: timer, notifier: notifier)
    }

    @discardableResult
    private func add(_ e: Env, _ name: String = "Dips", order: Int = 0, sets: Int = 3, reps: Int = 10,
                     rest: Int = 90, type: ExerciseType = .dynamic, group: UUID? = nil) -> TrainingExercise {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: rest,
                                  trainingDay: e.day, type: type)
        ex.ladderGroupID = group
        e.ctx.insert(ex)
        return ex
    }

    func testLogUsesTargetAndStartsRest() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .logged(cardCompleted: false))
        XCTAssertEqual(ex.setLogs.map(\.value), [10])
        XCTAssertEqual(e.timer.remaining(at: clock), 90)
    }

    func testLadderLogsCurrentRung() throws {
        let e = try makeEnv()
        let g = UUID()
        let rungs = (1...5).map { add(e, "Pull-ups", order: $0, sets: 1, reps: $0, group: g) }
        let card = WorkoutCard.makeCards(from: rungs)[0]
        for _ in 0..<3 { e.vm.logNextSet(in: card, isLastCard: false) }
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(rungs[3].setLogs.map(\.value), [4])
        XCTAssertEqual(rungs[4].setsDone, 0)
    }

    func testCompletingCardReportsIt() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .logged(cardCompleted: true))
    }

    func testNoRestAfterFinalSetOfLastCard() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testFinalSetOfLastCardStopsRunningRest() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 2)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: false))
        XCTAssertTrue(e.timer.isRunning(at: clock))
        let cancelsBefore = e.notifier.cancelCount
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
        XCTAssertGreaterThan(e.notifier.cancelCount, cancelsBefore)
    }

    func testSessionLogsOneWithoutRest() throws {
        let e = try makeEnv()
        let ex = add(e, "Warmup", sets: 1, reps: 15, type: .warmup)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(ex.setLogs.map(\.value), [1])
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testCompleteCardIsNothingToLog() throws {
        let e = try makeEnv()
        let ex = add(e, sets: 1)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(e.vm.logNextSet(in: card, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testLogHoldStoresActualSeconds() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 3, reps: 45, rest: 60, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 38, isLastCard: false), .logged(cardCompleted: false))
        XCTAssertEqual(ex.setLogs.map(\.value), [38])
        XCTAssertEqual(e.timer.remaining(at: clock), 60)
    }

    func testLogHoldOfZeroSecondsLogsNothing() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 3, reps: 45, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 0, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testLogHoldOnRepsCardLogsNothing() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 30, isLastCard: false), .nothingToLog)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertTrue(ex.setLogs.isEmpty)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testFinalHoldOfLastCardStopsRunningRest() throws {
        let e = try makeEnv()
        let ex = add(e, "Plank", sets: 2, reps: 45, type: .staticType)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logHold(in: card, seconds: 50, isLastCard: true)
        XCTAssertTrue(e.timer.isRunning(at: clock))
        XCTAssertEqual(e.vm.logHold(in: card, seconds: 20, isLastCard: true), .logged(cardCompleted: true))
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testUndoStopsRest() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertTrue(e.timer.isRunning(at: clock))
        e.vm.undoLastSet(in: card)
        XCTAssertEqual(ex.setsDone, 0)
        XCTAssertFalse(e.timer.isRunning(at: clock))
    }

    func testWorkoutStartUsesLogWithinThreeHoursBeforeOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0), b = add(e, "Rows", order: 1)
        let oneHourBefore = clock.addingTimeInterval(-3600)
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(-600), exercise: a))
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: oneHourBefore, exercise: b))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), oneHourBefore)
    }

    func testWorkoutStartIgnoresLogEightHoursBeforeOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0)
        // A morning GtG set from Home, 8 hours before the workout screen opened.
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(-8 * 3600), exercise: a))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    func testWorkoutStartIgnoresLogAfterOpened() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0)
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: clock.addingTimeInterval(120), exercise: a))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    func testWorkoutStartFallsBackToOpenedAt() throws {
        let e = try makeEnv()
        add(e)
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }

    private func pastDay(_ e: Env, daysAgo: Int, reps: Int) {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: e.day.date)!
        let day = TrainingDay(date: date)
        e.ctx.insert(day)
        let ex = TrainingExercise(name: "Dips", order: 0, sets: 2, reps: reps, rest: 90,
                                  setsDone: 2, trainingDay: day, type: .dynamic)
        e.ctx.insert(ex)
    }

    func testHistoriesUsePastDaysOnly() throws {
        let e = try makeEnv()
        let today = add(e)
        today.setsDone = 3
        pastDay(e, daysAgo: 1, reps: 8)
        pastDay(e, daysAgo: 3, reps: 12)
        let cards = WorkoutCard.makeCards(from: [today])
        let history = e.vm.histories(for: cards, before: e.day.date)[cards[0].id]
        XCTAssertEqual(history, ExerciseHistory(lastTime: "8 · 8", best: "12 reps"))
    }

    func testHistoriesRespectDayLimit() throws {
        let e = try makeEnv()
        let today = add(e)
        pastDay(e, daysAgo: 1, reps: 8)
        pastDay(e, daysAgo: 3, reps: 12)
        let cards = WorkoutCard.makeCards(from: [today])
        let history = e.vm.histories(for: cards, before: e.day.date, dayLimit: 1)[cards[0].id]
        XCTAssertEqual(history, ExerciseHistory(lastTime: "8 · 8", best: "8 reps"))
    }

    func testHistoriesAreEmptyWithoutPastDays() throws {
        let e = try makeEnv()
        let cards = WorkoutCard.makeCards(from: [add(e)])
        XCTAssertEqual(e.vm.histories(for: cards, before: e.day.date)[cards[0].id], .empty)
    }

    func testElapsedClockFormats() {
        XCTAssertEqual(0.elapsedClock, "0:00")
        XCTAssertEqual(1122.elapsedClock, "18:42")
        XCTAssertEqual(3599.elapsedClock, "59:59")
        XCTAssertEqual(3600.elapsedClock, "1:00:00")
        XCTAssertEqual(4325.elapsedClock, "1:12:05")
        XCTAssertEqual((-5).elapsedClock, "0:00")
    }
}
