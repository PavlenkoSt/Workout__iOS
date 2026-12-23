//
//  WorkoutApp.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import os
import SwiftData
import SwiftUI
import Toasts
import UserNotifications

@main
struct WorkoutApp: App {
    let container: ModelContainer
    /// GtG reminders on the shared container; the GtG screens re-plan through it after each change.
    let gtgReminders: GtgReminders
    /// Merges the duplicates that iCloud sync can make (two devices, same day or record).
    let syncMerger: SyncMergeScheduler
    /// The only watch link in the app. Active from launch, also a background launch with no scene;
    /// ContentView attaches the event applier and reports the first entitlement check.
    let watchSession: PhoneWatchSession
    @Environment(\.scenePhase) private var scenePhase

    init() {
        do {
            let (container, mode) = try ModelContainerFactory.make()
            self.container = container
            SyncLog.logger.notice("Store opened, mode: \(String(describing: mode), privacy: .public)")
        } catch {
            // Both the CloudKit and the local store failed: nothing to show.
            fatalError("Could not initialize ModelContainer: \(error)")
        }
        #if DEBUG
        DebugLaunch.seedCompleteProgramIfAsked(in: container.mainContext)
        #endif
        syncMerger = SyncMergeScheduler(context: container.mainContext)
        syncMerger.start()
        watchSession = PhoneWatchSession.live(context: container.mainContext)
        watchSession.start()
        // A rest countdown from an earlier run (closed or killed app) must not stay on the Lock Screen.
        RestActivityController.shared.endOrphans()

        gtgReminders = GtgReminders(
            scheduler: SystemNotificationScheduler(),
            repository: GtgRepository(context: container.mainContext)
        )
        NotificationDelegate.shared.reminders = gtgReminders
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView(modelContext: container.mainContext, gtgReminders: gtgReminders,
                        watchSession: watchSession)
                .installToast(position: .bottom)
                // Launch, return to the app, and a new day (midnight, time zone) re-plan GtG reminders.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        Task { await gtgReminders.replanAll() }
                        syncMerger.sceneBecameActive()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(
                    for: UIApplication.significantTimeChangeNotification
                )) { _ in
                    Task { await gtgReminders.replanAll() }
                }
        }.modelContainer(container)
    }
}
