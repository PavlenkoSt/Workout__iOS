//
//  WorkoutApp.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI
import Toasts

@main
struct WorkoutApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(
                for: TrainingDay.self,
                TrainingExercise.self,
                Goal.self,
                RecordModel.self,
                Preset.self,
                PresetExercise.self,
                SetLog.self,
                GtgPlan.self,
                GtgSet.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: false)
            )
        } catch {
            fatalError("Could not initialize ModelContainer: \(error)")
        }
        // A rest countdown from an earlier run (closed or killed app) must not stay on the Lock Screen.
        RestActivityController.shared.endOrphans()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(modelContext: container.mainContext)
                .installToast(position: .bottom)
        }.modelContainer(container)
    }
}
