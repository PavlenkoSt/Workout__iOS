import Foundation
import HealthKit
import os

/// The Health side of a watch workout: an `HKWorkoutSession` with a live builder.
/// Every failure (no Health, access denied, a session error) is logged only: the workout on screen
/// runs the same without a session. `onSessionStarted` tells the workout that a session runs (it sends
/// `workoutStarted` at the first set); `workoutRecorded` goes to the phone only when the workout was saved.
@MainActor
final class WorkoutSessionController: NSObject, HKWorkoutSessionDelegate {
    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")
    static let dayMetadataKey = "RepStationDay"
    /// How long `end` waits for the session to report `.ended` before it ends the collection anyway.
    static let endedTimeout: Duration = .seconds(3)

    private let healthStore: HKHealthStore?
    private let send: (WatchEvent.Kind) -> Void
    private let onSessionStarted: () -> Void
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var startTask: Task<Void, Never>?
    private var endedContinuation: CheckedContinuation<Void, Never>?

    init(send: @escaping (WatchEvent.Kind) -> Void, onSessionStarted: @escaping () -> Void) {
        self.healthStore = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
        self.send = send
        self.onSessionStarted = onSessionStarted
        super.init()
    }

    var hasSession: Bool { session != nil }

    /// Starts the session in the background. The caller does not wait.
    func start(dayKey: String, at start: Date = Date()) {
        guard startTask == nil, session == nil else { return }
        startTask = Task { await self.begin(dayKey: dayKey, at: start) }
    }

    /// Takes over the session that was running when the app was killed. nil session: none to recover.
    func recover() async -> Bool {
        if session != nil { return true }
        guard let healthStore else { return false }
        do {
            guard let recovered = try await healthStore.recoverActiveWorkoutSession() else { return false }
            if session != nil { return true }
            recovered.delegate = self
            let builder = recovered.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore,
                                                         workoutConfiguration: recovered.workoutConfiguration)
            session = recovered
            self.builder = builder
            Self.logger.info("Recovered the watch workout session")
            return true
        } catch {
            Self.logger.error("Failed to recover the watch workout session: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// Ends the session in the background. `save` false (no sets logged) discards the workout and
    /// tells the phone nothing, so an empty workout never replaces the day's phone workout.
    func end(dayKey: String, at end: Date = Date(), save: Bool) {
        let pending = startTask
        // Holds `self` until the workout is saved, so the caller may drop the controller at once.
        Task {
            await pending?.value
            await self.finish(dayKey: dayKey, at: end, save: save)
        }
    }

    private func begin(dayKey: String, at start: Date) async {
        guard let healthStore else {
            Self.logger.info("Health is not available; the watch workout runs without a session")
            return
        }
        let workoutType = HKObjectType.workoutType()
        do {
            try await healthStore.requestAuthorization(
                toShare: [workoutType],
                read: [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
            )
        } catch {
            Self.logger.error("Health authorization failed: \(String(describing: error), privacy: .public)")
            return
        }
        guard healthStore.authorizationStatus(for: workoutType) == .sharingAuthorized else {
            Self.logger.info("Health workout sharing is not allowed; the watch workout runs without a session")
            return
        }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .functionalStrengthTraining
        configuration.locationType = .unknown
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            session.delegate = self
            self.session = session
            self.builder = builder
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            onSessionStarted()
        } catch {
            Self.logger.error("Failed to start the watch workout session: \(String(describing: error), privacy: .public)")
            session?.end()
            session = nil
            builder = nil
        }
    }

    private func finish(dayKey: String, at end: Date, save: Bool) async {
        guard let session, let builder else { return }
        await endSession(session)
        self.session = nil
        self.builder = nil
        do {
            try await builder.endCollection(at: end)
            guard save else {
                builder.discardWorkout()
                Self.logger.info("Discarded the watch workout: no sets logged")
                return
            }
            try await builder.addMetadata([Self.dayMetadataKey: dayKey])
            guard let workout = try await builder.finishWorkout() else {
                Self.logger.error("The watch workout builder returned no workout")
                return
            }
            Self.logger.info("Saved the watch workout")
            await deleteEarlierWorkouts(dayKey: dayKey, keeping: workout)
            send(.workoutRecorded(dayKey: dayKey, start: workout.startDate, end: workout.endDate))
        } catch {
            Self.logger.error("Failed to save the watch workout: \(String(describing: error), privacy: .public)")
        }
    }

    /// Deletes this app's earlier Health workouts of `dayKey` (a second workout on the same day), so the
    /// day keeps one workout: the one just saved. Only this app's own samples (`HKSource.default()`), like
    /// the phone. Runs after the save, so a failed save never loses the earlier workout. A failure is logged.
    private func deleteEarlierWorkouts(dayKey: String, keeping saved: HKWorkout) async {
        guard let healthStore else { return }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: Self.dayMetadataKey, allowedValues: [dayKey]),
            HKQuery.predicateForObjects(from: HKSource.default()),
        ])
        do {
            let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
            let earlier = try await descriptor.result(for: healthStore).filter { $0.uuid != saved.uuid }
            guard !earlier.isEmpty else { return }
            try await healthStore.delete(earlier)
            Self.logger.info("Deleted \(earlier.count, privacy: .public) earlier watch workout(s) of the same day")
        } catch {
            Self.logger.error("Failed to delete earlier watch workouts: \(String(describing: error), privacy: .public)")
        }
    }

    /// Ends `session` and waits for the delegate to report `.ended`, at most `endedTimeout`.
    private func endSession(_ session: HKWorkoutSession) async {
        guard session.state != .ended else { return }
        let timeout = Task {
            try? await Task.sleep(for: Self.endedTimeout)
            guard !Task.isCancelled, self.endedContinuation != nil else { return }
            Self.logger.error("The watch workout session did not report its end in time")
            self.resumeEnded()
        }
        await withCheckedContinuation { continuation in
            endedContinuation = continuation
            session.end()
        }
        timeout.cancel()
    }

    private func resumeEnded() {
        endedContinuation?.resume()
        endedContinuation = nil
    }

    // MARK: HKWorkoutSessionDelegate (called on a background queue)

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        Self.logger.info("Watch workout session state \(fromState.rawValue, privacy: .public) → \(toState.rawValue, privacy: .public)")
        if toState == .ended {
            Task { @MainActor [weak self] in self?.resumeEnded() }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Self.logger.error("Watch workout session failed: \(String(describing: error), privacy: .public)")
    }
}
