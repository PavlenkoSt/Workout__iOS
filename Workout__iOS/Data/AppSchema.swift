import SwiftData

/// The single list of SwiftData model types. The app container, the test container
/// and the migration test all build their schema from it.
enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        TrainingDay.self,
        TrainingExercise.self,
        Goal.self,
        RecordModel.self,
        Preset.self,
        PresetExercise.self,
        SetLog.self,
        GtgPlan.self,
        GtgSet.self,
        ProgramEnrollment.self,
    ]
}
