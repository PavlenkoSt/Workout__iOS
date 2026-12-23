import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class PresetLadderGroupTests: XCTestCase {
    private func addExercise(
        _ name: String, order: Int, group: UUID?, preset: Preset, ctx: ModelContext
    ) {
        let ex = PresetExercise(
            name: name, order: order, sets: 1, reps: order + 1, rest: 60,
            preset: preset, type: group == nil ? .dynamic : .ladder)
        ex.ladderGroupID = group
        ctx.insert(ex)
    }

    private func makeDay(
        from groups: [(String, UUID?)], date: Date
    ) async throws -> (ModelContainer, [TrainingExercise]) {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let preset = Preset(name: "P")
        ctx.insert(preset)
        for (i, g) in groups.enumerated() {
            addExercise(g.0, order: i, group: g.1, preset: preset, ctx: ctx)
        }
        try ctx.save()
        let repo = PresetsRepository(context: ctx)
        try await repo.createTrainingDayFromPreset(date: date, preset: preset)
        let days = try ctx.fetch(FetchDescriptor<TrainingDay>())
        let exercises = (days.first?.exercises ?? []).sorted { $0.order < $1.order }
        return (container, exercises)
    }

    func testDayFromPresetKeepsLadderGrouping() async throws {
        let p = UUID()
        let (container, ex) = try await makeDay(
            from: [("Warmup", nil), ("Pull-ups", p), ("Pull-ups", p), ("Pull-ups", p), ("Dips", nil)],
            date: Date())
        _ = container
        XCTAssertEqual(ex.count, 5)
        XCTAssertNil(ex[0].ladderGroupID)
        XCTAssertNil(ex[4].ladderGroupID)
        let ids = Set(ex[1...3].compactMap(\.ladderGroupID))
        XCTAssertEqual(ids.count, 1)
        XCTAssertEqual(ex[1...3].filter { $0.ladderGroupID != nil }.count, 3)
    }

    func testDayFromPresetGetsFreshGroupID() async throws {
        let p = UUID()
        let (container, ex) = try await makeDay(
            from: [("A", p), ("A", p)], date: Date())
        _ = container
        XCTAssertNotNil(ex[0].ladderGroupID)
        XCTAssertNotEqual(ex[0].ladderGroupID, p)
    }

    func testTwoGroupsInPresetStayTwoGroups() async throws {
        let p1 = UUID(), p2 = UUID()
        let (container, ex) = try await makeDay(
            from: [("A", p1), ("A", p1), ("B", p2), ("B", p2)], date: Date())
        _ = container
        XCTAssertEqual(ex[0].ladderGroupID, ex[1].ladderGroupID)
        XCTAssertEqual(ex[2].ladderGroupID, ex[3].ladderGroupID)
        XCTAssertNotEqual(ex[0].ladderGroupID, ex[2].ladderGroupID)
        XCTAssertNotNil(ex[0].ladderGroupID)
        XCTAssertNotNil(ex[2].ladderGroupID)
    }

    func testDayFromPresetOrdersSharedOrderRowsLikeThePresetScreen() async throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let preset = Preset(name: "P")
        ctx.insert(preset)
        // Inserted against plan order: all rows share one `order`, so content decides.
        for name in ["F", "E", "D", "C", "B", "A"] {
            addExercise(name, order: 0, group: nil, preset: preset, ctx: ctx)
        }
        try ctx.save()
        let expected = preset.exercises.sorted(by: PlanOrdering.precedes).map(\.name)

        try await PresetsRepository(context: ctx)
            .createTrainingDayFromPreset(date: Date(), preset: preset)

        let day = try XCTUnwrap(ctx.fetch(FetchDescriptor<TrainingDay>()).first)
        let names = (day.exercises ?? []).sorted { $0.order < $1.order }.map(\.name)
        XCTAssertEqual(names, expected)
        XCTAssertEqual(names, ["A", "B", "C", "D", "E", "F"])
    }

    // MARK: - A day that already exists

    /// A preset with a warm-up first, like a saved copy of a ready workout.
    private func warmupPreset(ctx: ModelContext) throws -> Preset {
        let preset = Preset(name: "P")
        ctx.insert(preset)
        ctx.insert(PresetExercise(name: "Warm-up", order: 0, sets: 1, reps: 1, rest: 0,
                                  preset: preset, type: .warmup))
        ctx.insert(PresetExercise(name: "Dips", order: 1, sets: 3, reps: 10, rest: 90,
                                  preset: preset, type: .dynamic))
        try ctx.save()
        return preset
    }

    func testUseOnDayWithExercises_appendsAfterHighestOrderWithoutWarmup() async throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let date = Calendar.current.startOfDay(for: Date())
        let day = TrainingDay(date: date)
        ctx.insert(day)
        for (order, name) in [(0, "Pull-ups"), (4, "Squats")] {
            ctx.insert(TrainingExercise(name: name, order: order, sets: 3, reps: 5, rest: 60,
                                        trainingDay: day, type: .dynamic))
        }
        let preset = try warmupPreset(ctx: ctx)

        try await PresetsRepository(context: ctx)
            .createTrainingDayFromPreset(date: date.addingTimeInterval(3600), preset: preset)

        let days = try ctx.fetch(FetchDescriptor<TrainingDay>())
        XCTAssertEqual(days.count, 1)
        let rows = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(rows.map(\.name), ["Pull-ups", "Squats", "Dips"])
        XCTAssertEqual(rows.map(\.order), [0, 4, 5])
    }

    func testUseOnEmptyExistingDay_addsAllRowsToThatDay() async throws {
        let container = try TestModelContainer.make()
        let ctx = container.mainContext
        let date = Calendar.current.startOfDay(for: Date())
        let day = TrainingDay(date: date)
        ctx.insert(day)
        let preset = try warmupPreset(ctx: ctx)

        try await PresetsRepository(context: ctx).createTrainingDayFromPreset(date: date, preset: preset)

        XCTAssertEqual(try ctx.fetch(FetchDescriptor<TrainingDay>()).count, 1)
        let rows = day.exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(rows.map(\.name), ["Warm-up", "Dips"])
        XCTAssertEqual(rows.map(\.order), [0, 1])
    }
}
