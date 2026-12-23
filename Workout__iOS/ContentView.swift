//
//  ContentView.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI

enum Tabs: Equatable, Hashable {
    case home
    case gtg
    case goals
    case records
    case presets
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Tabs = .home

    @StateObject private var trainingViewModel: TrainingViewModel
    @StateObject private var goalsViewModel: GoalsViewModel
    @StateObject private var recordsViewModel: RecordsViewModel
    @StateObject private var presetsViewModel: PresetsViewModel
    @StateObject private var workoutViewModel: WorkoutViewModel
    @StateObject private var gtgViewModel: GtgViewModel
    @StateObject private var monetizationViewModel = MonetizationViewModel()
    /// The only coordinator in the app, so every Health write goes through one exporter.
    @StateObject private var healthCoordinator: HealthExportCoordinator

    @State private var isShowingPaywall = false

    init(modelContext: ModelContext, gtgReminders: GtgReminders? = nil,
         healthStore: HealthWorkoutStoring = HealthKitWorkoutStore()) {
        let trainingRepository = TrainingRepository(context: modelContext)
        let recordsRepository = RecordsRepository(context: modelContext)
        let goalsRepository = GoalsRepository(context: modelContext)
        let presetsRepository = PresetsRepository(context: modelContext)

        _trainingViewModel = StateObject(
            wrappedValue: TrainingViewModel(
                repository: trainingRepository,
                presetsRepository: presetsRepository
            )
        )

        _workoutViewModel = StateObject(
            wrappedValue: WorkoutViewModel(
                repository: trainingRepository,
                restTimer: RestTimer(),
                recordsRepository: recordsRepository,
                restActivity: RestActivityController.shared
            )
        )

        _goalsViewModel = StateObject(
            wrappedValue: GoalsViewModel(
                repository: goalsRepository,
                recordsRepository: recordsRepository
            )
        )

        _recordsViewModel = StateObject(
            wrappedValue: RecordsViewModel(repository: recordsRepository)
        )

        _presetsViewModel = StateObject(
            wrappedValue: PresetsViewModel(repository: presetsRepository)
        )

        _healthCoordinator = StateObject(wrappedValue: HealthExportCoordinator(store: healthStore))

        _gtgViewModel = StateObject(
            wrappedValue: GtgViewModel(
                repository: GtgRepository(context: modelContext),
                reminders: gtgReminders
            )
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Today", systemImage: "calendar", value: .home) {
                Home(
                    viewModel: trainingViewModel,
                    workoutViewModel: workoutViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall,
                    gtgViewModel: gtgViewModel,
                    openGtg: { selectedTab = .gtg },
                    healthCoordinator: healthCoordinator
                )
            }
            Tab("GtG", systemImage: "bolt.fill", value: .gtg) {
                Gtg(
                    viewModel: gtgViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Presets", systemImage: "square.stack.3d.up", value: .presets) {
                NavigationStack {
                    Presets(
                        viewModel: presetsViewModel,
                        monetizationState: monetizationViewModel.state,
                        presentPaywall: presentPaywall
                    )
                }
            }
            Tab("Goals", systemImage: "target", value: .goals) {
                Goals(
                    viewModel: goalsViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Records", systemImage: "trophy", value: .records) {
                Records(
                    viewModel: recordsViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
        }
        .sheet(isPresented: $isShowingPaywall) {
            PaywallSheet(viewModel: monetizationViewModel)
        }
        .onChange(of: monetizationViewModel.state.isPro, initial: true) { _, isPro in
            workoutViewModel.isPro = isPro
            gtgViewModel.isPro = isPro
        }
        .task {
            await monetizationViewModel.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await monetizationViewModel.refresh() }
            }
        }
    }

    private func presentPaywall() {
        isShowingPaywall = true
    }
}

#Preview {
    let container = try! ModelContainer(
        for: TrainingDay.self,
        TrainingExercise.self,
        Goal.self,
        RecordModel.self,
        Preset.self,
        PresetExercise.self,
        SetLog.self,
        GtgPlan.self,
        GtgSet.self,
        configurations: .init(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    return ContentView(modelContext: container.mainContext, healthStore: PreviewHealthStore())
        .modelContainer(container)
}
