//
//  ContentView.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI

/// Tab order: Today · Plans · GtG · Progress.
enum Tabs: Equatable, Hashable {
    case home
    case plans
    case gtg
    case progress
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: Tabs = .home
    @State private var plansPath: [PlansRoute] = []
    @State private var progressSegment: ProgressSegment = .records
    /// Plans asks Home to show today (and maybe open the workout) through this.
    @State private var todayRequest: TodayRequest?

    @StateObject private var trainingViewModel: TrainingViewModel
    @StateObject private var goalsViewModel: GoalsViewModel
    @StateObject private var recordsViewModel: RecordsViewModel
    @StateObject private var presetsViewModel: PresetsViewModel
    @StateObject private var workoutViewModel: WorkoutViewModel
    @StateObject private var gtgViewModel: GtgViewModel
    /// The one program service: Plans, the program screens and the Today band share it.
    @StateObject private var programService: ProgramService
    @StateObject private var monetizationViewModel = MonetizationViewModel()
    /// The only coordinator in the app, so every Health write goes through one exporter.
    @StateObject private var healthCoordinator: HealthExportCoordinator
    /// Days recorded on the watch; the same instance skips phone Health saves and takes watch events.
    @State private var watchMarks: WatchWorkoutMarks
    /// The app's watch link (made at launch); nil in previews.
    private let watchSession: PhoneWatchSession?

    @State private var isShowingPaywall = false
    private let modelContext: ModelContext

    init(modelContext: ModelContext, gtgReminders: GtgReminders? = nil,
         healthStore: HealthWorkoutStoring = HealthKitWorkoutStore(), watchSession: PhoneWatchSession? = nil) {
        self.watchSession = watchSession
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

        _programService = StateObject(wrappedValue: ProgramService(context: modelContext))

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
                    healthCoordinator: healthCoordinator,
                    todayRequest: todayRequest,
                    programService: programService,
                    openPlans: {
                        plansPath = []
                        selectedTab = .plans
                    }
                )
            }
            Tab("Plans", systemImage: "square.stack.3d.up", value: .plans) {
                Plans(
                    presetsViewModel: presetsViewModel,
                    programService: programService,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall,
                    onProgramStarted: {
                        plansPath = []
                        showToday(opensWorkout: false)
                    },
                    openWorkoutToday: { showToday(opensWorkout: true) },
                    path: $plansPath
                )
            }
            Tab("GtG", systemImage: "bolt.fill", value: .gtg) {
                Gtg(
                    viewModel: gtgViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall
                )
            }
            Tab("Progress", systemImage: "trophy", value: .progress) {
                ProgressTab(
                    recordsViewModel: recordsViewModel,
                    goalsViewModel: goalsViewModel,
                    monetizationState: monetizationViewModel.state,
                    presentPaywall: presentPaywall,
                    segment: $progressSegment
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
        .onChange(of: monetizationViewModel.state.hasCheckedEntitlements) { _, checked in
            // The session holds its first snapshot until this, so a Pro user's watch never shows the Pro lock.
            if checked { watchSession?.entitlementsChecked(isPro: monetizationViewModel.state.isPro) }
        }
        .task {
            attachWatchApplier()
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

    /// Switches to Today, selects today and, if asked, opens the workout screen.
    private func showToday(opensWorkout: Bool) {
        selectedTab = .home
        todayRequest = TodayRequest(opensWorkout: opensWorkout)
    }

    /// Lets the watch session apply events (buffered ones first). Health removals go through the
    /// coordinator's one exporter.
    private func attachWatchApplier() {
        guard let watchSession else { return }
        let coordinator = healthCoordinator
        let applier = WatchEventApplier(
            context: modelContext,
            workout: workoutViewModel,
            gtg: gtgViewModel,
            marks: watchMarks,
            removeHealthWorkout: { coordinator.removeWorkout(dayKey: $0) }
        )
        watchSession.attach { applier.apply($0) }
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
        ProgramEnrollment.self,
        configurations: .init(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    return ContentView(modelContext: container.mainContext, healthStore: PreviewHealthStore())
        .modelContainer(container)
}
