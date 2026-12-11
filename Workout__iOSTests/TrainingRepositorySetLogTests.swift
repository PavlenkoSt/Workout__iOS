import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class TrainingRepositorySetLogTests: XCTestCase {
    private func make(sets: Int) throws -> (ModelContainer, TrainingRepository, TrainingExercise) {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let day = TrainingDay(date: Date().startOfDay); ctx.insert(day)
        let ex = TrainingExercise(name: "Push-ups", sets: sets, reps: 8, rest: 60, trainingDay: day, type: .dynamic)
        ctx.insert(ex)
        return (container, TrainingRepository(context: ctx), ex)
    }

    func testLogSetAppendsLogAndIncrementsSetsDone() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        XCTAssertTrue(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 1)
        XCTAssertEqual(ex.setLogs.count, 1)
        XCTAssertEqual(ex.setLogs[0].index, 0)
        XCTAssertEqual(ex.setLogs[0].value, 8)
    }

    func testLogSetStopsAtPlannedSets() throws {
        let (c, repo, ex) = try make(sets: 1)
        defer { withExtendedLifetime(c) {} }
        XCTAssertTrue(try repo.logSet(for: ex, value: 8))
        XCTAssertFalse(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testLogSetWhenSetsReducedBelowDone() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        for _ in 0..<3 { try repo.logSet(for: ex, value: 8) }
        ex.sets = 2
        XCTAssertFalse(try repo.logSet(for: ex, value: 8))
        XCTAssertEqual(ex.setsDone, 3)
    }

    func testUndoRemovesHighestIndexLog() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        try repo.logSet(for: ex, value: 8)
        try repo.logSet(for: ex, value: 6)
        XCTAssertTrue(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setLogs.count, 1)
        XCTAssertEqual(ex.setLogs[0].value, 8)
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testUndoLegacySetWithoutLog() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        ex.setsDone = 2
        XCTAssertTrue(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setsDone, 1)
    }

    func testUndoAtZeroReturnsFalse() throws {
        let (c, repo, ex) = try make(sets: 3)
        defer { withExtendedLifetime(c) {} }
        XCTAssertFalse(try repo.undoLastSet(for: ex))
        XCTAssertEqual(ex.setsDone, 0)
    }
}
