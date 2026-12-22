import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class GtgRepositoryTests: XCTestCase {
    private var container: ModelContainer!
    private var repository: GtgRepository!

    override func setUpWithError() throws {
        container = try TestModelContainer.make()
        repository = GtgRepository(context: container.mainContext)
    }

    private func setCount() throws -> Int {
        try container.mainContext.fetchCount(FetchDescriptor<GtgSet>())
    }

    private func plan(_ name: String, order: Int = 0, createdAt: TimeInterval = 0) -> GtgPlan {
        GtgPlan(name: name, unit: .reps, perSet: 5, createdAt: Date(timeIntervalSince1970: createdAt), order: order)
    }

    func testDefaults() {
        let plan = GtgPlan(name: "Dips", unit: .sec, perSet: 20)
        XCTAssertEqual(plan.unit, .sec)
        XCTAssertEqual(plan.setsGoal, 8)
        XCTAssertEqual(plan.windowStart, 9 * 60)
        XCTAssertEqual(plan.windowEnd, 20 * 60)
        XCTAssertEqual(plan.intervalMinutes, 60)
        XCTAssertTrue(plan.isActive)
        XCTAssertFalse(plan.remindersOn)
        XCTAssertNil(plan.maxValue)
        XCTAssertNil(plan.maxTestedAt)
        XCTAssertNotEqual(plan.id, GtgPlan(name: "Dips", unit: .sec, perSet: 20).id)
    }

    func testPlansSortedByOrderThenCreation() throws {
        try repository.add(plan("C", order: 1))
        try repository.add(plan("B", order: 0, createdAt: 200))
        try repository.add(plan("A", order: 0, createdAt: 100))
        XCTAssertEqual(try repository.plans().map(\.name), ["A", "B", "C"])
    }

    func testLogAndDeleteSet() throws {
        let pullUps = plan("Pull-ups")
        try repository.add(pullUps)
        let at = Date(timeIntervalSince1970: 1_000)
        try repository.logSet(pullUps, value: 5, at: at)
        XCTAssertEqual(pullUps.sets.map(\.value), [5])
        XCTAssertEqual(pullUps.sets.first?.loggedAt, at)

        try repository.deleteSet(try XCTUnwrap(pullUps.sets.first))
        XCTAssertTrue(pullUps.sets.isEmpty)
        XCTAssertEqual(try setCount(), 0)
    }

    func testDeletingPlanCascadesToItsSetsOnly() throws {
        let pullUps = plan("Pull-ups")
        let dips = plan("Dips")
        try repository.add(pullUps)
        try repository.add(dips)
        try repository.logSet(pullUps, value: 5, at: .distantPast)
        try repository.logSet(pullUps, value: 5, at: .distantPast)
        try repository.logSet(dips, value: 3, at: .distantPast)

        try repository.delete(pullUps)

        XCTAssertEqual(try repository.plans().map(\.name), ["Dips"])
        XCTAssertEqual(try setCount(), 1)
    }
}
