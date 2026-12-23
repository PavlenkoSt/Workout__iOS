import XCTest
@testable import Workout__iOS

@MainActor
final class ProgramBandModelTests: XCTestCase {
    private var firstPullUp: Program { ProgramCatalog.program(id: "first-pull-up")! }

    private func status(done: Set<Int>, next: Int?, isPaused: Bool = false) -> ProgramStatus {
        let enrollment = ProgramEnrollment(programID: firstPullUp.id, startDate: Date(), weekdays: [1, 3, 5])
        enrollment.isPaused = isPaused
        return ProgramStatus(program: firstPullUp, enrollment: enrollment, doneSessions: done, nextSession: next)
    }

    /// Review Focus 5: no enrollment, no band.
    func test_make_nilWithoutStatus() {
        XCTAssertNil(ProgramBandModel.make(status: nil))
    }

    func test_make_activeTitles() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0, 1, 2, 3], next: 4)))
        XCTAssertEqual(model.title, "First pull-up · Week 2")
        XCTAssertEqual(model.subtitle, "Workout 2 of 3 this week")
        XCTAssertEqual(model.week, 2)
        XCTAssertEqual(model.progress, 4.0 / 18.0, accuracy: 0.0001)
        XCTAssertFalse(model.isComplete)
        XCTAssertFalse(model.isPaused)
    }

    func test_make_firstDay() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [], next: 0)))
        XCTAssertEqual(model.title, "First pull-up · Week 1")
        XCTAssertEqual(model.subtitle, "Workout 1 of 3 this week")
        XCTAssertEqual(model.progress, 0)
    }

    func test_make_paused_subtitle() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0, 1, 2, 3], next: 4, isPaused: true)))
        XCTAssertEqual(model.title, "First pull-up · Week 2")
        XCTAssertEqual(model.subtitle, "Paused")
        XCTAssertTrue(model.isPaused)
        XCTAssertFalse(model.isComplete)
    }

    func test_make_complete() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: Set(0..<18), next: nil)))
        XCTAssertEqual(model.title, "Program complete")
        XCTAssertEqual(model.subtitle, "First pull-up")
        XCTAssertTrue(model.isComplete)
        XCTAssertFalse(model.isPaused)
        XCTAssertEqual(model.progress, 1, accuracy: 0.0001)
    }

    /// A paused enrollment that is complete shows the complete band, not "Paused".
    func test_make_completeWinsOverPaused() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: Set(0..<18), next: nil, isPaused: true)))
        XCTAssertEqual(model.title, "Program complete")
        XCTAssertFalse(model.isPaused)
    }

    // MARK: - The session on the selected day (spec decision 9)

    func test_make_selectedDayHoldsDoneSession0() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0], next: 1), selectedSession: 0))
        XCTAssertEqual(model.title, "First pull-up · Week 1")
        XCTAssertEqual(model.subtitle, "Workout 1 of 3 this week")
        XCTAssertEqual(model.week, 1)
    }

    func test_make_selectedDayHoldsSession4() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0, 1], next: 2), selectedSession: 4))
        XCTAssertEqual(model.title, "First pull-up · Week 2")
        XCTAssertEqual(model.subtitle, "Workout 2 of 3 this week")
    }

    func test_make_selectedDayWithoutProgramWork_usesNextSession() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0, 1, 2, 3], next: 4), selectedSession: nil))
        XCTAssertEqual(model.title, "First pull-up · Week 2")
        XCTAssertEqual(model.subtitle, "Workout 2 of 3 this week")
    }

    func test_make_pausedWinsOverSelectedSession() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0], next: 1, isPaused: true), selectedSession: 4))
        XCTAssertEqual(model.title, "First pull-up · Week 2")
        XCTAssertEqual(model.subtitle, "Paused")
    }

    func test_make_completeWinsOverSelectedSession() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: Set(0..<18), next: nil), selectedSession: 4))
        XCTAssertEqual(model.title, "Program complete")
        XCTAssertEqual(model.subtitle, "First pull-up")
    }

    func test_accessibilityValue_countsDoneWorkouts() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [0, 1, 2, 3], next: 4)))
        XCTAssertEqual(model.accessibilityValue, "4 of 18 workouts done")
        let complete = try XCTUnwrap(ProgramBandModel.make(status: status(done: Set(0..<18), next: nil)))
        XCTAssertEqual(complete.accessibilityValue, "18 of 18 workouts done")
    }

    func test_accessibilityLabel() throws {
        let model = try XCTUnwrap(ProgramBandModel.make(status: status(done: [], next: 0)))
        XCTAssertEqual(model.accessibilityLabel, "First pull-up · Week 1, Workout 1 of 3 this week")
    }
}
