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
    /// Days recorded on the watch; the same instance skips phone Health saves and takes watch events.
    @State private var watchMarks: WatchWorkoutMarks
    /// The only watch link in the app; made on first appearance.
    @State private var watchSession: PhoneWatchSession?

    @State private var isShowingPaywall = false
    private let modelContext: ModelContext

    init(modelContext: ModelContext, gtgReminders: GtgReminders? = nil,
         healthStore: HealthWorkoutStoring = HealthKitWorkoutStore()) {
        let trainingRepository = TrainingRepository(context: modelContext)
        let recordsRepository = RecordsRepository(context: modelContext)
        let goalsRepository = GoalsRepository(context: modelContext)
        let presetsRepository = PresetsRepository(context: modelContext)
        self.modelContext = modelContext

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

        let marks = WatchWorkoutMarks()
        _watchMarks = State(initialValue: marks)
        _healthCoordinator = StateObject(wrappedValue: HealthExportCoordinator(
            store: healthStore,
            skipDay: { marks.isRecordedOnWatch(dayKey: $0, now: Date()) }
        ))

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
            watchSession?.isPro = isPro
        }
        .task {
            await monetizationViewModel.refresh()
            // After the first entitlement check, so a Pro user's watch never shows the Pro lock.
            startWatchSession()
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

    /// Connects to the watch once. Health removals go through the coordinator's one exporter.
    private func startWatchSession() {
        guard watchSession == nil else { return }
        let coordinator = healthCoordinator
        let applier = WatchEventApplier(
            context: modelContext,
            workout: workoutViewModel,
            gtg: gtgViewModel,
            marks: watchMarks,
            removeHealthWorkout: { coordinator.removeWorkout(dayKey: $0) }
        )
        let session = PhoneWatchSession.live(context: modelContext, applier: applier,
                                             isPro: monetizationViewModel.state.isPro)
        session.start()
        watchSession = session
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
