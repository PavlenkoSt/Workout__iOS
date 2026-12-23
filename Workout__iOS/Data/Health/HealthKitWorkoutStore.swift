import Foundation
import HealthKit

/// `HealthWorkoutStoring` on HealthKit. Write-only: it shares workouts and reads nothing.
nonisolated final class HealthKitWorkoutStore: HealthWorkoutStoring {
    /// Metadata key that marks this app's workout for a training day (`yyyy-MM-dd`).
    static let dayMetadataKey = "RepStationDay"

    private let healthStore = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func isAuthorized() -> Bool {
        healthStore.authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }

    func requestAuthorization() async throws {
        try await healthStore.requestAuthorization(toShare: [.workoutType()], read: [])
    }

    func deleteWorkouts(dayKey: String) async throws {
        _ = try await healthStore.deleteObjects(of: .workoutType(),
                                                predicate: Self.deletePredicate(dayKey: dayKey, source: .default()))
    }

    /// This app's workouts for `dayKey`, from `source` only. HealthKit can let the iOS app delete samples
    /// of its watch app, and the watch workout carries the same `RepStationDay`, so the source must match too.
    static func deletePredicate(dayKey: String, source: HKSource) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: dayMetadataKey, allowedValues: [dayKey]),
            HKQuery.predicateForObjects(from: source),
        ])
    }

    func saveWorkout(_ request: HealthWorkoutRequest) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .functionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: configuration, device: .local())
        try await builder.beginCollection(at: request.start)
        try await builder.addMetadata([Self.dayMetadataKey: request.dayKey])
        try await builder.endCollection(at: request.end)
        _ = try await builder.finishWorkout()
    }
}
