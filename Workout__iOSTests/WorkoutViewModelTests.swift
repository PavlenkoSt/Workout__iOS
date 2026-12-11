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

    func testOverrideIsLoggedOnceThenCleared() throws {
        let e = try makeEnv()
        let ex = add(e)
        let card = WorkoutCard.makeCards(from: [ex])[0]
        e.vm.valueOverride = 8
        e.vm.logNextSet(in: card, isLastCard: false)
        XCTAssertEqual(ex.setLogs.map(\.value), [8])
        XCTAssertNil(e.vm.valueOverride)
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

    func testWorkoutStartUsesEarliestLog() throws {
        let e = try makeEnv()
        let a = add(e, "Dips", order: 0), b = add(e, "Rows", order: 1)
        let t1 = Date(timeIntervalSince1970: 500), t2 = Date(timeIntervalSince1970: 900)
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: t2, exercise: a))
        e.ctx.insert(SetLog(index: 0, value: 5, loggedAt: t1, exercise: b))
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), t1)
    }

    func testWorkoutStartFallsBackToOpenedAt() throws {
        let e = try makeEnv()
        add(e)
        XCTAssertEqual(e.vm.workoutStart(for: e.day, openedAt: clock), clock)
    }
}
