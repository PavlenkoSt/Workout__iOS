import SwiftUI

@main
struct RepStationWatchApp: App {
    @WKApplicationDelegateAdaptor private var appDelegate: WatchAppDelegate

    private var model: WatchAppModel { appDelegate.model }

    /// nil (Start off) while a Health workout recovery runs.
    private var startAction: ((WatchDay) -> Void)? {
        model.isRecovering ? nil : { [model] day in model.startWorkout(day) }
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                if let workout = model.workout {
                    WorkoutPagerView(workout: workout, canEnd: !model.isRecovering,
                                     onEnd: model.endWorkout, onClose: model.closeWorkout)
                } else {
                    StartView(store: model.store, onStartWorkout: startAction)
                }
            }
            .preferredColorScheme(.dark)
            .task { model.start() }
        }
    }
}
