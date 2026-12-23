import XCTest
import SwiftData
@testable import Workout__iOS

/// The models exactly as they shipped before the CloudKit-compatible schema (git c5b3972):
/// a unique `TrainingDay.date`, non-optional `trainingDay` / `preset`, attributes without defaults.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [TrainingDay.self, TrainingExercise.self, Goal.self, RecordModel.self, Preset.self,
         PresetExercise.self, SetLog.self, GtgPlan.self, GtgSet.self]
    }

    @Model
    final class TrainingDay {
        @Attribute(.unique)
        var date: Date

        @Relationship(deleteRule: .cascade, inverse: \TrainingExercise.trainingDay)
        var exercises: [TrainingExercise] = []

        init(date: Date) {
            self.date = date
        }
    }

    @Model
    final class TrainingExercise {
        var order: Int
        var name: String
        var sets: Int
        var setsDone: Int
        var reps: Int
        var rest: Int
        var type: ExerciseType

        var trainingDay: TrainingDay

        @Relationship(deleteRule: .cascade, inverse: \SetLog.exercise) var setLogs: [SetLog] = []
        var ladderGroupID: UUID? = nil

        init(name: String, order: Int = 0, sets: Int, reps: Int, rest: Int, setsDone: Int = 0,
             trainingDay: TrainingDay, type: ExerciseType) {
            self.name = name
            self.order = order
            self.rest = rest
            self.reps = reps
            self.sets = sets
            self.setsDone = setsDone
            self.trainingDay = trainingDay
            self.type = type
        }
    }

    @Model
    final class SetLog {
        var index: Int
        var value: Int
        var loggedAt: Date
        var exercise: TrainingExercise?

        init(index: Int, value: Int, loggedAt: Date, exercise: TrainingExercise) {
            self.index = index
            self.value = value
            self.loggedAt = loggedAt
            self.exercise = exercise
        }
    }

    @Model
    final class Goal {
        var name: String
        var count: Int
        var targetCount: Int
        var unit: GoalUnit

        init(name: String, count: Int, targetCount: Int, unit: GoalUnit) {
            self.name = name
            self.count = count
            self.targetCount = targetCount
            self.unit = unit
        }
    }

    @Model
    final class RecordModel {
        var exercise: String
        var count: Int
        var unit: RecordUnit
        var date: Date
        var isAutomatic: Bool = false

        init(exercise: String, count: Int, unit: RecordUnit, date: Date, isAutomatic: Bool = false) {
            self.exercise = exercise
            self.count = count
            self.unit = unit
            self.date = date
            self.isAutomatic = isAutomatic
        }
    }

    @Model
    final class Preset {
        var name: String
        var order: Int

        @Relationship(deleteRule: .cascade, inverse: \PresetExercise.preset)
        var exercises: [PresetExercise] = []

        init(name: String, order: Int = 0) {
            self.name = name
            self.order = order
        }
    }

    @Model
    final class PresetExercise {
        var order: Int
        var name: String
        var sets: Int
        var reps: Int
        var rest: Int
        var type: ExerciseType
        var ladderGroupID: UUID? = nil

        var preset: Preset

        init(name: String, order: Int = 0, sets: Int, reps: Int, rest: Int, preset: Preset,
             type: ExerciseType) {
            self.name = name
            self.order = order
            self.rest = rest
            self.reps = reps
            self.sets = sets
            self.preset = preset
            self.type = type
        }
    }

    @Model
    final class GtgPlan {
        var id: UUID = UUID()
        var name: String = ""
        var unitRaw: Int = 0
        var perSet: Int = 1
        var setsGoal: Int = 8
        var maxValue: Int?
        var maxTestedAt: Date?
        var remindersOn: Bool = false
        var windowStart: Int = 540
        var windowEnd: Int = 1200
        var intervalMinutes: Int = 60
        var isActive: Bool = true
        var createdAt: Date = Date()
        var order: Int = 0

        @Relationship(deleteRule: .cascade, inverse: \GtgSet.plan)
        var sets: [GtgSet] = []

        init(name: String, perSet: Int) {
            self.name = name
            self.perSet = perSet
        }
    }

    @Model
    final class GtgSet {
        var value: Int = 0
        var loggedAt: Date = Date()
        var plan: GtgPlan?

        init(value: Int, loggedAt: Date, plan: GtgPlan? = nil) {
            self.value = value
            self.loggedAt = loggedAt
            self.plan = plan
        }
    }
}

@MainActor
final class StoreMigrationTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    func test_oldStoreOpensWithAllData() throws {
        let url = directory.appendingPathComponent("old.store")
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = 20
        let dayDate = Calendar.current.startOfDay(for: Calendar.current.date(from: components)!)
        let ladderID = UUID()

        try writeOldStore(at: url, dayDate: dayDate, ladderID: ladderID)

        let container = try ModelContainer(for: Schema(AppSchema.models),
                                           configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let ctx = container.mainContext

        let days = try ctx.fetch(FetchDescriptor<Workout__iOS.TrainingDay>())
        let exercises = try ctx.fetch(FetchDescriptor<Workout__iOS.TrainingExercise>())
        let setLogs = try ctx.fetch(FetchDescriptor<Workout__iOS.SetLog>())
        let presets = try ctx.fetch(FetchDescriptor<Workout__iOS.Preset>())
        let presetExercises = try ctx.fetch(FetchDescriptor<Workout__iOS.PresetExercise>())
        let goals = try ctx.fetch(FetchDescriptor<Workout__iOS.Goal>())
        let records = try ctx.fetch(FetchDescriptor<Workout__iOS.RecordModel>())
        let plans = try ctx.fetch(FetchDescriptor<Workout__iOS.GtgPlan>())
        let gtgSets = try ctx.fetch(FetchDescriptor<Workout__iOS.GtgSet>())

        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(exercises.count, 2)
        XCTAssertEqual(setLogs.count, 3)
        XCTAssertEqual(presets.count, 1)
        XCTAssertEqual(presetExercises.count, 2)
        XCTAssertEqual(goals.count, 1)
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(plans.count, 1)
        XCTAssertEqual(gtgSets.count, 2)

        let day = try XCTUnwrap(days.first)
        XCTAssertEqual(day.date, dayDate)
        XCTAssertEqual(day.createdAt, Date.distantPast, "rows from before the migration get the default")
        XCTAssertEqual(day.exercises.count, 2)
        for exercise in exercises {
            XCTAssertEqual(exercise.trainingDay?.persistentModelID, day.persistentModelID)
            XCTAssertEqual(exercise.ladderGroupID, ladderID)
            XCTAssertNil(exercise.programEnrollmentID)
            XCTAssertNil(exercise.programSessionIndex)
        }
        let sorted = exercises.sorted { $0.order < $1.order }
        XCTAssertEqual(sorted.map(\.order), [0, 1])
        XCTAssertEqual(sorted[0].setLogs.count, 3)
        for log in setLogs {
            XCTAssertEqual(log.exercise?.persistentModelID, sorted[0].persistentModelID)
        }

        let preset = try XCTUnwrap(presets.first)
        for presetExercise in presetExercises {
            XCTAssertEqual(presetExercise.preset?.persistentModelID, preset.persistentModelID)
        }
        XCTAssertEqual(preset.exercises.count, 2)

        XCTAssertEqual(Set(records.map(\.isAutomatic)), [true, false])
        XCTAssertEqual(goals.first?.targetCount, 100)

        let plan = try XCTUnwrap(plans.first)
        XCTAssertEqual(plan.sets.count, 2)
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<Workout__iOS.ProgramEnrollment>()), 0)
    }

    private func writeOldStore(at url: URL, dayDate: Date, ladderID: UUID) throws {
        let container = try ModelContainer(for: Schema(SchemaV1.models),
                                           configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let ctx = ModelContext(container)

        let day = SchemaV1.TrainingDay(date: dayDate)
        ctx.insert(day)
        let first = SchemaV1.TrainingExercise(name: "Pull-ups", order: 0, sets: 5, reps: 3, rest: 60,
                                              setsDone: 3, trainingDay: day, type: .ladder)
        first.ladderGroupID = ladderID
        let second = SchemaV1.TrainingExercise(name: "Pull-ups", order: 1, sets: 5, reps: 4, rest: 60,
                                               trainingDay: day, type: .ladder)
        second.ladderGroupID = ladderID
        ctx.insert(first)
        ctx.insert(second)
        for index in 0..<3 {
            ctx.insert(SchemaV1.SetLog(index: index, value: 3, loggedAt: dayDate, exercise: first))
        }

        let preset = SchemaV1.Preset(name: "Upper")
        ctx.insert(preset)
        ctx.insert(SchemaV1.PresetExercise(name: "Dips", order: 0, sets: 3, reps: 10, rest: 90,
                                           preset: preset, type: .dynamic))
        ctx.insert(SchemaV1.PresetExercise(name: "Plank", order: 1, sets: 3, reps: 30, rest: 60,
                                           preset: preset, type: .staticType))

        ctx.insert(SchemaV1.Goal(name: "Push-ups", count: 40, targetCount: 100, unit: .reps))
        ctx.insert(SchemaV1.RecordModel(exercise: "Push-ups", count: 50, unit: .reps, date: dayDate))
        ctx.insert(SchemaV1.RecordModel(exercise: "Plank", count: 120, unit: .sec, date: dayDate,
                                        isAutomatic: true))

        let plan = SchemaV1.GtgPlan(name: "Pull-ups", perSet: 3)
        ctx.insert(plan)
        ctx.insert(SchemaV1.GtgSet(value: 3, loggedAt: dayDate, plan: plan))
        ctx.insert(SchemaV1.GtgSet(value: 3, loggedAt: dayDate, plan: plan))

        try ctx.save()
    }
}
