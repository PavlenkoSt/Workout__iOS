import Foundation
import Observation
import os
import WatchKit

/// Owns the store, the running workout and its Health session. Brings a workout back after the app
/// was killed: from Health workout recovery, or at a relaunch from the saved workout state.
@MainActor
@Observable
final class WatchAppModel {
    private nonisolated static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "watch")

    let store: WatchStore
    private(set) var workout: WatchWorkout?

    @ObservationIgnored private var health: WorkoutSessionController?
    @ObservationIgnored private let stateFileURL: URL?
    @ObservationIgnored private var recoveryStarted = false

    init() {
        let store = WatchStore.live()
        let stateFileURL = WatchWorkout.defaultStateFileURL
        self.store = store
        self.stateFileURL = stateFileURL
        // Show a saved workout from the first frame; its Health session is taken over in `recoverWorkout`.
        if let saved = WatchWorkout.loadState(at: stateFileURL) {
            workout = WatchWorkout(state: saved, store: store, stateFileURL: stateFileURL)
            Self.logger.info("Restored the watch workout screen state")
        }
    }

    func start() {
        store.start()
        recoverWorkout()
    }

    /// Opens the pager at once; the Health session starts behind it and never blocks the workout.
    func startWorkout(_ day: WatchDay) {
        guard workout == nil else { return }
        let newWorkout = WatchWorkout(day: day, store: store, stateFileURL: stateFileURL)
        workout = newWorkout
        let controller = makeController()
        controller.start(dayKey: day.dayKey, at: newWorkout.startedAt)
        health = controller
    }

    func endWorkout() {
        guard let workout else { return }
        let end = Date()
        workout.end(now: end)
        health?.end(dayKey: workout.dayKey, at: end, save: workout.setsLogged > 0)
        health = nil
    }

    /// After the Finished screen.
    func closeWorkout() {
        workout = nil
    }

    /// Takes over a Health session left running by a killed app (once per launch). With a session but
    /// no saved state, the session ends without a save: the day and the sets are unknown.
    func recoverWorkout() {
        guard !recoveryStarted else { return }
        recoveryStarted = true
        let controller = health ?? makeController()
        Task {
            guard await controller.recover() else { return }
            if let workout, workout.summary == nil {
                health = controller
            } else {
                Self.logger.error("Recovered a watch workout session without saved state; it ends without a save")
                controller.end(dayKey: "", save: false)
            }
        }
    }

    private func makeController() -> WorkoutSessionController {
        WorkoutSessionController { [store] kind in store.send(kind) }
    }
}

/// Receives Health workout recovery when watchOS relaunches the app during a workout.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    let model = WatchAppModel()

    func handleActiveWorkoutRecovery() {
        model.recoverWorkout()
    }
}
