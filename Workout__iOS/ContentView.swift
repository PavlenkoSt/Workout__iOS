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
    @StateObject private var monetizationViewModel = MonetizationViewModel()

    @State private var isShowingPaywall = false

    init(modelContext: ModelContext) {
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
                restTimer: RestTimer()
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
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                Home(
                    viewModel: trainingViewModel,
                    workoutViewModel: workoutViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Goals", systemImage: "checkmark", value: .goals) {
                Goals(
                    viewModel: goalsViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Records", systemImage: "star.fill", value: .records) {
                Records(
                    viewModel: recordsViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Presets", systemImage: "heart.fill", value: .presets) {
                NavigationStack {
                    Presets(
                        viewModel: presetsViewModel,
                        monetizationState: monetizationViewModel.state,
                        presentPaywall: presentPaywall
                    )
                }
            }
        }
        .tint(.indigo)
        .sheet(isPresented: $isShowingPaywall) {
            PaywallSheet(viewModel: monetizationViewModel)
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
        configurations: .init(isStoredInMemoryOnly: true)
    )
    return ContentView(modelContext: container.mainContext)
        .modelContainer(container)
}
