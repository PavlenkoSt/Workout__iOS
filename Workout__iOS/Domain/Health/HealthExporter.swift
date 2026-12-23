import Foundation
import os

/// Write access to the app's workouts in Apple Health.
nonisolated protocol HealthWorkoutStoring: Sendable {
    var isAvailable: Bool { get }
    func isAuthorized() -> Bool
    func requestAuthorization() async throws
    /// Deletes this app's workouts for the training day.
    func deleteWorkouts(dayKey: String) async throws
    func saveWorkout(_ request: HealthWorkoutRequest) async throws
}

/// Writes workouts off the main actor. Errors are logged and never reach the caller.
actor HealthExporter {
    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "health")

    private let store: HealthWorkoutStoring
    private var lastWrite: Task<Void, Never>?

    init(store: HealthWorkoutStoring) {
        self.store = store
    }

    /// Replaces the day's workout, so a day never has two.
    func export(_ request: HealthWorkoutRequest) async {
        await enqueue { store in
            do {
                // A failed delete skips the save: a second workout is worse than none.
                try await store.deleteWorkouts(dayKey: request.dayKey)
                try await store.saveWorkout(request)
            } catch {
                Self.logger.error("Health export failed: \(error, privacy: .public)")
            }
        }
    }

    func removeWorkout(dayKey: String) async {
        await enqueue { store in
            do {
                try await store.deleteWorkouts(dayKey: dayKey)
            } catch {
                Self.logger.error("Health workout removal failed: \(error, privacy: .public)")
            }
        }
    }

    /// Runs the writes one at a time. An actor alone lets a second call in at each `await`,
    /// which would let two exports both delete before either saves.
    private func enqueue(_ write: @escaping @Sendable (HealthWorkoutStoring) async -> Void) async {
        let previous = lastWrite
        let store = store
        let next = Task {
            await previous?.value
            guard store.isAvailable, store.isAuthorized() else { return }
            await write(store)
        }
        lastWrite = next
        await next.value
    }
}
