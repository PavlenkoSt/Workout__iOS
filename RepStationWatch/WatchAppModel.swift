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
    /// A workout ended while the recovery ran (no session yet): the recovered session ends with this.
    @ObservationIgnored private var endedDuringRecovery: (dayKey: String, end: Date, save: Bool)?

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

    /// Activates the watch link and takes over a running Health session. Safe to call many times
    /// (app launch, workout recovery, the first scene).
    func start() {
        store.start()
        recoverWorkout()
    }

    /// Opens the pager at once; the Health session starts behind it and never blocks the workout.
    /// Not while a recovery runs: a recovered session could then replace the new one.
    func startWorkout(_ day: WatchDay) {
        guard workout == nil, !isRecovering else { return }
        let newWorkout = WatchWorkout(day: day, store: store, stateFileURL: stateFileURL)
        workout = newWorkout
        let controller = makeController(for: newWorkout)
        controller.start(dayKey: day.dayKey, at: newWorkout.startedAt)
        health = controller
    }

    func endWorkout() {
        guard let workout, workout.summary == nil else { return }
        let end = Date()
        let save = workout.setsLogged > 0
        workout.end(now: end)
        if let health {
            health.end(dayKey: workout.dayKey, at: end, save: save)
        } else if isRecovering {
            // "End workout" is off during a recovery; this keeps the sets if it ends anyway.
            endedDuringRecovery = (workout.dayKey, end, save)
        }
        health = nil
    }

    /// After the Finished screen.
    func closeWorkout() {
        workout = nil
    }

    /// True while `recoverWorkout` waits for Health. "Start workout" is off meanwhile.
    private(set) var isRecovering = false

    /// Takes over a Health session left running by a killed app (once per launch). The recovered session
    /// is used only for a restored workout that has no session yet; else it ends without a save.
    func recoverWorkout() {
        guard !recoveryStarted else { return }
        recoveryStarted = true
        isRecovering = true
        let controller = makeController(for: nil)
        Task {
            defer { isRecovering = false }
            guard await controller.recover() else {
                endedDuringRecovery = nil
                return
            }
            if let ended = endedDuringRecovery {
                endedDuringRecovery = nil
                Self.logger.info("Ending the recovered watch workout session for a workout that ended meanwhile")
                controller.end(dayKey: ended.dayKey, at: ended.end, save: ended.save)
            } else if health == nil, let workout, workout.summary == nil {
                health = controller
                workout.healthSessionStarted()
            } else {
                Self.logger.error("Recovered a watch workout session that no workout can use; it ends without a save")
                controller.end(dayKey: "", save: false)
            }
        }
    }

    /// `workout` hears when its new session started; a recovered session is handed over in `recoverWorkout`.
    private func makeController(for workout: WatchWorkout?) -> WorkoutSessionController {
        WorkoutSessionController(send: { [store] kind in store.send(kind) },
                                 onSessionStarted: { [weak workout] in workout?.healthSessionStarted() })
    }
}

/// Receives Health workout recovery when watchOS relaunches the app during a workout.
/// Starts the watch link at launch, also when watchOS launches the app with no scene.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    let model = WatchAppModel()

    func applicationDidFinishLaunching() {
        model.start()
    }

    func handleActiveWorkoutRecovery() {
        model.start()
    }
}
