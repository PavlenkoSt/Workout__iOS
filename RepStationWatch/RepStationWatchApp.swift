import SwiftUI

@main
struct RepStationWatchApp: App {
    @State private var store = WatchStore.live()
    @State private var workout: WatchWorkout?
    @State private var health: WorkoutSessionController?

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                if let workout {
                    WorkoutPagerView(workout: workout, onEnd: endWorkout, onClose: { self.workout = nil })
                } else {
                    StartView(store: store, onStartWorkout: startWorkout)
                }
            }
            .preferredColorScheme(.dark)
            .task { store.start() }
        }
    }

    /// Opens the pager at once; the Health session starts behind it and never blocks the workout.
    private func startWorkout(_ day: WatchDay) {
        guard workout == nil else { return }
        let newWorkout = WatchWorkout(day: day, store: store)
        workout = newWorkout
        let controller = WorkoutSessionController { [store] kind in store.send(kind) }
        controller.start(dayKey: day.dayKey, at: newWorkout.startedAt)
        health = controller
    }

    private func endWorkout() {
        guard let workout else { return }
        let end = Date()
        workout.end(now: end)
        health?.end(dayKey: workout.dayKey, at: end)
        health = nil
    }
}
