import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class PresetRowTests: XCTestCase {
    private var container: ModelContainer!
    private var preset: Preset!

    override func setUp() async throws {
        container = try TestModelContainer.make()
        preset = Preset(name: "P")
        container.mainContext.insert(preset)
    }

    override func tearDown() async throws {
        preset = nil
        container = nil
    }

    @discardableResult
    private func add(
        _ name: String, order: Int, reps: Int = 10, type: ExerciseType = .dynamic, group: UUID? = nil
    ) -> PresetExercise {
        let ex = PresetExercise(
            name: name, order: order, sets: group == nil ? 3 : 1, reps: reps, rest: 60,
            preset: preset, type: type)
        ex.ladderGroupID = group
        container.mainContext.insert(ex)
        return ex
    }

    /// Warm-up, Pull-ups ladder 1 → 3, Dips, Hand balance, Rows ladder 5 → 3, Plank.
    private func sampleExercises() -> [PresetExercise] {
        let pull = UUID(), rows = UUID()
        return [
            add("Warmup", order: 0, type: .warmup),
            add("Pull-ups", order: 1, reps: 1, group: pull),
            add("Pull-ups", order: 2, reps: 2, group: pull),
            add("Pull-ups", order: 3, reps: 3, group: pull),
            add("Dips", order: 4),
            add("Hand balance", order: 5, type: .handBalanceSession),
            add("Rows", order: 6, reps: 5, group: rows),
            add("Rows", order: 7, reps: 4, group: rows),
            add("Rows", order: 8, reps: 3, group: rows),
            add("Plank", order: 9, reps: 45, type: .staticType),
        ]
    }

    func testLadderRungsMakeOneRow() {
        let rows = PresetRow.makeRows(from: sampleExercises().reversed())
        XCTAssertEqual(rows.map { getPresetExerciseName(exercise: $0.first) },
                       ["Warm-up", "Pull-ups", "Dips", "Hand balance session", "Rows", "Plank"])
        XCTAssertEqual(rows.map(\.exercises.count), [1, 3, 1, 1, 3, 1])
        XCTAssertEqual(rows.map(\.isLadder), [false, true, false, false, true, false])
        XCTAssertEqual(rows.map(\.icon), [.warmup, .ladder, .reps, .handBalance, .ladder, .hold])
        XCTAssertEqual(rows.map(\.structureLine),
                       ["Session", "Ladder 1 → 3", "3 × 10 · rest 60 s", "Session", "Ladder 5 → 3", "3 × 45 s"])
    }

    /// Same rule as Home cards: all rungs of one ladder make one row at the first rung's place.
    func testSameGroupSplitByAnotherExerciseMakesOneLadderRow() {
        let g = UUID()
        let rows = PresetRow.makeRows(from: [
            add("A", order: 0, reps: 1, group: g),
            add("B", order: 1),
            add("A", order: 2, reps: 2, group: g),
        ])
        XCTAssertEqual(rows.map(\.exercises.count), [2, 1])
        XCTAssertEqual(rows[0].exercises.map(\.reps), [1, 2])
    }

    func testOneColourPerRow() {
        let rows = PresetRow.makeRows(from: sampleExercises())
        // Sessions steel; the others cycle lime, orange, green. A ladder takes one colour.
        XCTAssertEqual(PresetRow.colors(for: rows), [.steel, .lime, .orange, .steel, .green, .lime])
    }

    func testMoveLadderRowMovesAllRungs() {
        let rows = PresetRow.makeRows(from: sampleExercises())
        // Move the Pull-ups ladder (row 1) to the end.
        let moved = PresetRow.move(rows, fromOffsets: IndexSet(integer: 1), toOffset: rows.count)
        XCTAssertEqual(moved.map(\.name),
                       ["Warmup", "Dips", "Hand balance", "Rows", "Rows", "Rows", "Plank",
                        "Pull-ups", "Pull-ups", "Pull-ups"])
        XCTAssertEqual(moved.map(\.order), Array(0..<10))
        XCTAssertEqual(moved.suffix(3).map(\.reps), [1, 2, 3])
        let regrouped = PresetRow.makeRows(from: moved)
        XCTAssertEqual(regrouped.map(\.exercises.count), [1, 1, 1, 3, 1, 3])
    }

    func testMoveRowUpPastLadder() {
        let rows = PresetRow.makeRows(from: sampleExercises())
        // Move Plank (row 5) to the top.
        let moved = PresetRow.move(rows, fromOffsets: IndexSet(integer: 5), toOffset: 0)
        XCTAssertEqual(moved.first?.name, "Plank")
        XCTAssertEqual(moved.map(\.order), Array(0..<10))
        XCTAssertEqual(PresetRow.makeRows(from: moved).map(\.exercises.count), [1, 1, 3, 1, 1, 3])
    }

    func testExerciseCountTextCountsLadderAsOne() {
        XCTAssertEqual(PresetRow.exerciseCountText(for: []), "0 exercises")
        let g = UUID()
        let ladder = [add("A", order: 0, reps: 1, group: g), add("A", order: 1, reps: 2, group: g)]
        XCTAssertEqual(PresetRow.exerciseCountText(for: ladder), "1 exercise")
        XCTAssertEqual(PresetRow.exerciseCountText(for: sampleExercises()), "6 exercises")
    }

    // MARK: - Equal orders (sync merge)

    func test_makeRows_rungSharingOrder_staysInOneLadderRow_inAnyInputOrder() {
        let group = UUID()
        let r = [add("Pull-ups", order: 0, reps: 1, group: group),
                 add("Pull-ups", order: 1, reps: 2, group: group),
                 add("Pull-ups", order: 2, reps: 3, group: group)]
        let abs = add("Abs", order: 1)

        let forward = PresetRow.makeRows(from: r + [abs])
        let backward = PresetRow.makeRows(from: [abs] + r.reversed())

        for rows in [forward, backward] {
            XCTAssertEqual(rows.count, 2)
            XCTAssertEqual(rows[0].exercises, r)
            XCTAssertEqual(rows[1].exercises, [abs])
        }
        XCTAssertEqual(forward.map(\.id), backward.map(\.id))
    }
}
