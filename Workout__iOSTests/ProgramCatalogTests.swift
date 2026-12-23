import XCTest
@testable import Workout__iOS

@MainActor
final class ProgramCatalogTests: XCTestCase {
    func test_ids_areUniqueAcrossProgramsAndWorkouts() {
        let ids = ProgramCatalog.programs.map(\.id) + ProgramCatalog.workouts.map(\.id)
        XCTAssertEqual(ids.count, 12)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func test_freeSet_matchesSpec() {
        XCTAssertEqual(
            ProgramCatalog.programs.filter(\.isFree).map(\.id),
            ["first-pull-up", "push-up-builder"])
        XCTAssertEqual(
            ProgramCatalog.workouts.filter(\.isFree).map(\.id),
            ["street-classic", "home-full-body", "core-l-sit"])
    }

    func test_blocks_coverEveryWeekExactlyOnce() {
        for program in ProgramCatalog.programs {
            XCTAssertEqual(
                program.blocks.flatMap { Array($0.weeks) }, Array(1...program.weeks), program.id)
        }
    }

    func test_firstPullUp_week3Session_matchesSpec() throws {
        let program = try XCTUnwrap(ProgramCatalog.program(id: "first-pull-up"))
        XCTAssertEqual(program.exercises(forSession: 6), [
            .hold("Dead hang", 3, 30, rest: 60),
            .reps("Negative pull-ups", 4, 4, rest: 90),
            .hold("Flexed-arm hang", 3, 10, rest: 90),
            .reps("Australian rows", 3, 10, rest: 60),
        ])
    }

    func test_pushUpBuilder_week6_isFourByTwenty() throws {
        let program = try XCTUnwrap(ProgramCatalog.program(id: "push-up-builder"))
        XCTAssertEqual(program.exercises(forSession: 15).first, .reps("Push-ups", 4, 20, rest: 90))
    }

    func test_weekOfSession() throws {
        let program = try XCTUnwrap(ProgramCatalog.program(id: "first-pull-up"))
        XCTAssertEqual([0, 2, 3, 17].map { program.week(ofSession: $0) }, [1, 1, 2, 6])
        XCTAssertEqual(program.sessionCount, 18)
    }

    func test_blockTitle_usesEnDash() {
        XCTAssertEqual(PlanWeekBlock(weeks: 1...2, exercises: []).title, "Week 1–2")
        XCTAssertEqual(PlanWeekBlock(weeks: 3...3, exercises: []).title, "Week 3")
    }

    func test_lookup_byID() {
        XCTAssertEqual(ProgramCatalog.workout(id: "street-classic")?.name, "Street classic")
        XCTAssertNil(ProgramCatalog.program(id: "street-classic"))
        XCTAssertNotNil(ProgramCatalog.program(id: ProgramCatalog.recommendedFirstProgramID))
    }
}
