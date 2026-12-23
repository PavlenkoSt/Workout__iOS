import XCTest
@testable import Workout__iOS

@MainActor
final class PlansSectionsTests: XCTestCase {
    func test_sections_freeFirstThenPro() {
        let sections = PlansSections.make(isPro: false)
        XCTAssertEqual(sections.programs.map(\.id), [
            "first-pull-up", "push-up-builder", "pull-up-ladders",
            "dips-parallel-bars", "fitness-test-prep", "hand-balance-basics",
        ])
        XCTAssertEqual(Array(sections.workouts.prefix(3).map(\.id)),
                       ["street-classic", "home-full-body", "core-l-sit"])
        XCTAssertTrue(sections.workouts.prefix(3).allSatisfy(\.isFree))
        XCTAssertTrue(sections.workouts.dropFirst(3).allSatisfy { !$0.isFree })
    }

    func test_sections_keepLockedItemsAndProOrder() {
        let free = PlansSections.make(isPro: false)
        let pro = PlansSections.make(isPro: true)
        XCTAssertEqual(free.programs.count, ProgramCatalog.programs.count)
        XCTAssertEqual(free.workouts.count, ProgramCatalog.workouts.count)
        XCTAssertEqual(pro.programs.map(\.id), free.programs.map(\.id))
        XCTAssertEqual(pro.workouts.map(\.id), free.workouts.map(\.id))
    }

    func test_sections_freeFirst_whenCatalogMixesOrder() {
        struct Item { let id: String; let isFree: Bool }
        let items = [Item(id: "a", isFree: false), Item(id: "b", isFree: true),
                     Item(id: "c", isFree: false), Item(id: "d", isFree: true)]
        let ordered = PlansSections.freeFirst(items, isFree: \.isFree)
        XCTAssertEqual(ordered.map(\.id), ["b", "d", "a", "c"])
    }

    func test_workoutLine_namesAndMinutes() {
        let street = ProgramCatalog.workout(id: "street-classic")!
        XCTAssertEqual(PlansSections.workoutLine(street), "Pull-ups, dips, push-ups · 30 min")
        let core = ProgramCatalog.workout(id: "core-l-sit")!
        XCTAssertEqual(PlansSections.workoutLine(core), "Tuck L-sit, hollow hold, plank · 15 min")
    }

    func test_programLines() {
        let first = ProgramCatalog.program(id: "first-pull-up")!
        XCTAssertEqual(PlansSections.programLabel(first), "Bar · Beginner")
        XCTAssertEqual(PlansSections.programLength(first), "6 weeks · 3 days a week")
    }

    func test_isLocked_onlyProItemsWithoutPro() {
        XCTAssertFalse(PlansSections.isLocked(isFree: true, isPro: false))
        XCTAssertTrue(PlansSections.isLocked(isFree: false, isPro: false))
        XCTAssertFalse(PlansSections.isLocked(isFree: false, isPro: true))
    }
}
