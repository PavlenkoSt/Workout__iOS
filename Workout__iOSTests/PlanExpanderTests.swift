import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class PlanExpanderTests: XCTestCase {
    private var container: ModelContainer!
    private var day: TrainingDay!

    override func setUp() async throws {
        container = try TestModelContainer.make()
        day = TrainingDay(date: Date().startOfDay)
        container.mainContext.insert(day)
    }

    private func expand(
        _ plan: [PlanExercise], startingOrder: Int = 0, includeWarmup: Bool = false
    ) -> [TrainingExercise] {
        PlanExpander.exercises(
            for: plan, in: day, startingOrder: startingOrder, includeWarmup: includeWarmup)
    }

    func test_expand_withWarmup_ordersFromStartingOrder() throws {
        let workout = try XCTUnwrap(ProgramCatalog.workout(id: "street-classic"))
        let rows = expand(workout.exercises, startingOrder: 4, includeWarmup: true)

        // warm-up, 5 pull-up rungs, 8 dip rungs, push-ups, knee raises
        XCTAssertEqual(rows.map(\.order), Array(4..<20))
        let warmup = rows[0]
        XCTAssertEqual(warmup.name, "Warm-up")
        XCTAssertEqual(warmup.type, .warmup)
        XCTAssertEqual([warmup.sets, warmup.reps, warmup.rest], [1, 1, 0])

        let pullUps = Array(rows[1...5])
        XCTAssertEqual(pullUps.map(\.reps), [1, 2, 3, 4, 5])
        XCTAssertEqual(Set(pullUps.map(\.ladderGroupID)).count, 1)
        XCTAssertNotNil(pullUps[0].ladderGroupID)

        let dips = Array(rows[6...13])
        XCTAssertEqual(dips.map(\.reps), [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(Set(dips.map(\.ladderGroupID)).count, 1)
        XCTAssertNotEqual(dips[0].ladderGroupID, pullUps[0].ladderGroupID)

        let pushUps = rows[14]
        XCTAssertEqual(pushUps.name, "Push-ups")
        XCTAssertEqual([pushUps.sets, pushUps.reps, pushUps.rest], [4, 15, 60])
        XCTAssertEqual(pushUps.type, .dynamic)
        XCTAssertNil(pushUps.ladderGroupID)
    }

    func test_expand_withoutWarmup_startsWithFirstExercise() {
        let rows = expand([.reps("Squats", 4, 20, rest: 60)], startingOrder: 2)
        XCTAssertEqual(rows.map(\.name), ["Squats"])
        XCTAssertEqual(rows.map(\.order), [2])
    }

    func test_expand_ladderCount3_makesThreeGroups() {
        let rows = expand([.ladder("Pull-ups", from: 1, to: 3, rest: 60, count: 3)])
        XCTAssertEqual(rows.map(\.reps), [1, 2, 3, 1, 2, 3, 1, 2, 3])
        XCTAssertEqual(rows.map(\.order), Array(0..<9))
        XCTAssertEqual(Set(rows.compactMap(\.ladderGroupID)).count, 3)
        for start in [0, 3, 6] {
            XCTAssertEqual(Set(rows[start..<start + 3].map(\.ladderGroupID)).count, 1)
        }
        XCTAssertTrue(rows.allSatisfy { $0.type == .dynamic && $0.sets == 1 && $0.rest == 60 })
    }

    func test_expand_hold_usesStaticTypeAndSeconds() throws {
        let row = try XCTUnwrap(expand([.hold("Plank", 3, 45, rest: 45)]).first)
        XCTAssertEqual(row.type, .staticType)
        XCTAssertEqual([row.sets, row.reps, row.rest], [3, 45, 45])
    }

    func test_expand_session_isOneRow() throws {
        let rows = expand([.session("Hand balance practice", .handBalanceSession)])
        XCTAssertEqual(rows.count, 1)
        let row = try XCTUnwrap(rows.first)
        XCTAssertEqual(row.name, "Hand balance practice")
        XCTAssertEqual(row.type, .handBalanceSession)
        XCTAssertEqual([row.sets, row.reps, row.rest], [1, 1, 0])
    }
}
