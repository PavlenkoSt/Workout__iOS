import SwiftUI

@main
struct RepStationWatchApp: App {
    @WKApplicationDelegateAdaptor private var appDelegate: WatchAppDelegate

    private var model: WatchAppModel { appDelegate.model }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                if let workout = model.workout {
                    WorkoutPagerView(workout: workout, onEnd: model.endWorkout, onClose: model.closeWorkout)
                } else {
                    StartView(store: model.store, onStartWorkout: model.startWorkout)
                }
            }
            .preferredColorScheme(.dark)
            .task { model.start() }
        }
    }
}
