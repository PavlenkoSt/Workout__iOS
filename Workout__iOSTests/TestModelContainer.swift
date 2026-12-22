import SwiftData
@testable import Workout__iOS

@MainActor
enum TestModelContainer {
    static func make() throws -> ModelContainer {
        try ModelContainer(
            for: TrainingDay.self,
            TrainingExercise.self,
            Goal.self,
            RecordModel.self,
            Preset.self,
            PresetExercise.self,
            SetLog.self,
            GtgPlan.self,
            GtgSet.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
