//
//  Home.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import Combine
import CoreData
import SwiftData
import SwiftUI
import Toasts
import _SwiftData_SwiftUI

enum HomeSheetType: Identifiable, Hashable {
    /// The exercise sheet. `editing` is the exercise to update; nil adds a new one. It travels
    /// in the sheet item, so the sheet never reads a state that has not arrived yet.
    case exercise(editing: TrainingExercise?)
    case saveAsPreset
    case statistics

    var id: Self { self }
}

/// A request from another tab to show today on Home and, if asked, open the workout screen.
/// Each request has its own id, so the same request twice still acts twice.
struct TodayRequest: Equatable {
    let id = UUID()
    var opensWorkout = false
}

/// Screens pushed over Today.
enum HomeRoute: Hashable {
    /// The program of the band, in `.active` mode, by `ProgramEnrollment.id`. The route
    /// carries the id: a destination closure can read an older copy of Home's state.
    case activeProgram(UUID)
    /// A catalog program in `.browse` mode (the empty-day card), by `Program.id`.
    case program(String)
}

struct Home: View {
    @ObservedObject var viewModel: TrainingViewModel
    let workoutViewModel: WorkoutViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    var gtgViewModel: GtgViewModel?
    /// Selects the GtG tab.
    var openGtg: () -> Void = {}
    @ObservedObject var healthCoordinator: HealthExportCoordinator
    /// Set by Plans ("Start program", "Do it today"): selects today, and may open the workout.
    var todayRequest: TodayRequest?
    /// The band, the program screens and the empty-day card go through it.
    @ObservedObject var programService: ProgramService
    /// Selects the Plans tab ("See all programs", "Pick the next one").
    var openPlans: () -> Void = {}

    @State var selectedDay: Date = Date().startOfDay
    /// "Today" for the GtG strip; moves on at midnight and when the app returns.
    @State private var gtgNow = Date()
    /// Progress suggestions of the shown day, keyed by `WorkoutCard.id`.
    @State private var suggestions: [PersistentIdentifier: ProgressSuggestion] = [:]
    /// Cards whose suggestion was dismissed on the shown day (in memory only).
    @State private var dismissedSuggestions: Set<PersistentIdentifier> = []
    /// Goes up each time the app becomes active, so a sync change to a past day refreshes chips.
    @State private var activations = 0
    @Environment(\.scenePhase) private var scenePhase

    @State private var homePath: [HomeRoute] = []
    /// The status of the enrollment that Today shows; nil hides the band.
    @State private var programStatus: ProgramStatus?
    /// Whether an enrollment is shown; nil until the first read, so the empty-day offer never
    /// flashes for a user with a program.
    @State private var hasProgram: Bool?
    /// Goes up on each save, service action and activation; the program is read again then.
    @State private var programReads = 0

    @Query var trainingDays: [TrainingDay]
    @Query var presets: [Preset]
    @Query(filter: #Predicate<GtgPlan> { $0.isActive },
           sort: [SortDescriptor(\GtgPlan.order), SortDescriptor(\GtgPlan.createdAt)])
    var activeGtgPlans: [GtgPlan]

    /// Sync can leave two days for one date for a while; show the one with exercises.
    var trainingDay: TrainingDay? {
        // A deleted day can stay in the query for one pass after "Delete training day".
        TrainingDay.displayDay(among: trainingDays.filter {
            HomeLive.isLive($0) && Calendar.current.isDate($0.date, inSameDayAs: selectedDay)
        })
    }

    var exercises: [TrainingExercise] {
        HomeLive.exercises(of: trainingDay)
    }

    /// Changes when the suggestions of the shown day can change: another day, a set logged or
    /// undone, a plan edited, or a new calendar day.
    private struct SuggestionKey: Hashable {
        let day: PersistentIdentifier?
        let today: Date
        let orders: [Int]
        let done: [Int]
        let reps: [Int]
        let sets: [Int]
        let names: [String]
        let types: [ExerciseType]
        let groups: [UUID?]
        let activations: Int
    }

    private var suggestionKey: SuggestionKey {
        SuggestionKey(
            day: trainingDay?.persistentModelID,
            today: gtgNow.startOfDay,
            orders: exercises.map(\.order),
            done: exercises.map(\.setsDone),
            reps: exercises.map(\.reps),
            sets: exercises.map(\.sets),
            names: exercises.map(\.name),
            types: exercises.map(\.type),
            groups: exercises.map(\.ladderGroupID),
            activations: activations
        )
    }

    /// The session of the shown enrollment on the selected day, if that day has its work.
    private var selectedSession: Int? {
        guard let id = programStatus?.enrollment.id else { return nil }
        return exercises.filter { $0.programEnrollmentID == id }.compactMap(\.programSessionIndex).min()
    }

    private var visibleSuggestions: [PersistentIdentifier: ProgressSuggestion] {
        suggestions.filter { !dismissedSuggestions.contains($0.key) }
    }

    var body: some View {
        NavigationStack(path: $homePath) {
            content
                // Hidden, but pushed screens read it as the back button title.
                .navigationTitle("Today")
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: HomeRoute.self, destination: destination)
        }
        .task(id: programReads) { readProgram() }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            programReads += 1
        }
        // iCloud changes land without a save of this context.
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
            .receive(on: DispatchQueue.main)) { _ in
            programReads += 1
        }
        .onReceive(programService.objectWillChange) { _ in
            programReads += 1
        }
    }

    private var content: some View {
        HomeContent(
            selectedDate: $selectedDay,
            workoutViewModel: workoutViewModel,
            isLoading: false,
            trainingDay: trainingDay,
            trainingDays: trainingDays,
            exercises: exercises,
            presetCount: presets.count,
            monetizationState: monetizationState,
            presentPaywall: presentPaywall,
            gtgPlans: activeGtgPlans,
            gtgNow: gtgNow,
            onGtgLog: { gtgViewModel?.log($0) },
            onOpenGtg: openGtg,
            isOfferingHealthConnect: healthCoordinator.isOfferingConnect,
            canConnectHealth: healthCoordinator.canOfferConnect,
            onWorkoutClosed: { healthCoordinator.workoutClosed($0) },
            onConnectHealth: { Task { await healthCoordinator.connect() } },
            onHealthNotNow: { healthCoordinator.notNow() },
            onSubmitDefaultExercise: { result, exerciseToEdit in
                if let exerciseToEdit {
                    viewModel.updateDefaultExercise(
                        exerciseToEdit: exerciseToEdit,
                        exerciseFormResult: result
                    )
                } else {
                    viewModel.addDefaultExercise(
                        date: selectedDay,
                        exerciseFormResult: result
                    )
                }
            },
            onSubmitLadderExercise: { result in
                viewModel.addLadderExercise(
                    date: selectedDay,
                    exerciseFormResult: result
                )
            },
            onSubmitSimpleExercise: { result, exerciseToEdit in
                if let exerciseToEdit {
                    viewModel.updateSimpleExercise(
                        exerciseToEdit: exerciseToEdit,
                        exerciseFormResult: result
                    )
                } else {
                    viewModel.addSimpleExercise(
                        date: selectedDay,
                        exerciseFormResult: result
                    )
                }
            },
            onDeleteTrainingDay: { trainingDay in
                viewModel.deleteTrainingDay(trainingDay: trainingDay)
            },
            onDeleteExercise: { exercise in
                viewModel.deleteExercise(exercise)
            },
            onDeleteExercises: { exercises in
                viewModel.deleteExercises(exercises)
            },
            onMoveCards: { source, destination in
                viewModel.moveCards(in: exercises, from: source, to: destination)
            },
            saveAsPreset: { trainingDay, saveAsPresetSubmitResult in
                viewModel.saveTrainingDayAsPreset(
                    trainingDay: trainingDay,
                    saveAsPresetSubmitResult: saveAsPresetSubmitResult
                )
            },
            saveChanges: {
                viewModel.saveChanges()
            },
            onIncrementSet: { viewModel.incrementSet($0) },
            onDecrementSet: { viewModel.decrementSet($0) },
            suggestions: visibleSuggestions,
            onApplySuggestion: { suggestion, card in
                // Gone at once, so a second tap cannot add another rung before the recompute.
                suggestions[card.id] = nil
                viewModel.apply(suggestion, to: card)
                if let trainingDay {
                    suggestions = viewModel.suggestions(for: trainingDay, today: gtgNow)
                }
            },
            onDismissSuggestion: { dismissedSuggestions.insert($0.id) },
            openWorkoutRequest: todayRequest?.opensWorkout == true ? todayRequest?.id : nil,
            programBand: ProgramBandModel.make(status: programStatus, selectedSession: selectedSession),
            hasProgram: hasProgram,
            onOpenProgram: {
                guard let enrollment = programStatus?.enrollment else { return }
                homePath = [.activeProgram(enrollment.id)]
            },
            onOpenFirstProgram: { homePath = [.program(ProgramCatalog.recommendedFirstProgramID)] },
            onSeeAllPrograms: openPlans
        )
        .onChange(of: todayRequest) { _, request in
            guard request != nil else { return }
            homePath = []
            gtgNow = Date()
            selectedDay = Date().startOfDay
        }
        .task(id: suggestionKey) {
            guard let trainingDay else {
                suggestions = [:]
                return
            }
            suggestions = viewModel.suggestions(for: trainingDay, today: gtgNow)
        }
        // "Dismiss" hides a chip for that exercise on that day (card ids differ per day), until a
        // new calendar day.
        .onChange(of: gtgNow.startOfDay) { _, _ in
            dismissedSuggestions = []
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            gtgNow = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                gtgNow = Date()
                activations += 1
                programReads += 1
            }
        }
    }

    // MARK: - Program

    /// Reads the shown enrollment and its status. A complete one is marked finished here (a
    /// save), never while the view renders. A read failure hides the band.
    private func readProgram() {
        do {
            guard let enrollment = try programService.activeEnrollment() else {
                programStatus = nil
                hasProgram = false
                return
            }
            hasProgram = true
            try programService.finishIfComplete(enrollment)
            programStatus = try programService.status(of: enrollment)
        } catch {
            // `hasProgram` keeps its last value: after a read error the empty-day offer stays
            // hidden on purpose, so a user with a program is never offered one by mistake.
            programStatus = nil
        }
    }

    @ViewBuilder
    private func destination(_ route: HomeRoute) -> some View {
        switch route {
        case .activeProgram(let id):
            ActiveProgramDestination(
                enrollmentID: id,
                programService: programService,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                onEnded: { homePath = [] },
                onPickNext: {
                    homePath = []
                    openPlans()
                }
            )
        case .program(let id):
            if let program = ProgramCatalog.program(id: id) {
                ProgramScreen(
                    program: program,
                    mode: .browse,
                    programService: programService,
                    monetizationState: monetizationState,
                    presentPaywall: presentPaywall,
                    onStarted: {
                        homePath = []
                        gtgNow = Date()
                        selectedDay = Date().startOfDay
                    }
                )
            }
        }
    }
}

/// The program screen of the enrollment with `enrollmentID`, only while it is still the one that
/// Today shows. Else (stopped, dismissed, replaced by a sync merge) it goes back to Today.
private struct ActiveProgramDestination: View {
    let enrollmentID: UUID
    @ObservedObject var programService: ProgramService
    let monetizationState: MonetizationState
    let presentPaywall: () -> Void
    let onEnded: () -> Void
    let onPickNext: () -> Void

    var body: some View {
        if let enrollment = try? programService.activeEnrollment(), enrollment.id == enrollmentID,
           let program = ProgramCatalog.program(id: enrollment.programID) {
            ProgramScreen(
                program: program,
                mode: .active(enrollment),
                programService: programService,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                onEnded: onEnded,
                onPickNext: onPickNext
            )
        } else {
            Color.clear.onAppear(perform: onEnded)
        }
    }
}

struct HomeContent: View {
    @Environment(\.presentToast) var presentToast

    @State var activeSheet: HomeSheetType? = nil
    @State private var exerciseDetentHeight: CGFloat = 0
    @State private var saveAsPresetDetentHeight: CGFloat = 0
    @State private var statisticsDetentHeight: CGFloat = 0
    @State private var isShowingWorkout = false
    /// Set when a Plans request may open the workout; the open checks the day first.
    @State private var isWorkoutOpenPending = false
    /// True from opening the workout until its cover has finished leaving.
    @State private var isWorkoutCoverUp = false
    @State private var isShowingHealthSheet = false
    /// Set by "Connect"; any other dismissal of the Health sheet counts as "Not now".
    @State private var healthSheetConnects = false

    @Binding var selectedDate: Date

    let workoutViewModel: WorkoutViewModel
    var isLoading: Bool
    var trainingDay: TrainingDay?
    var trainingDays: [TrainingDay]
    var exercises: [TrainingExercise]
    var presetCount: Int
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    /// Active GtG plans in plan order; the strip shows while there is one.
    var gtgPlans: [GtgPlan] = []
    var gtgNow: Date = Date()
    var onGtgLog: (GtgPlan) -> Void = { _ in }
    var onOpenGtg: () -> Void = {}
    /// The one-time Apple Health offer is waiting to show.
    var isOfferingHealthConnect: Bool = false
    /// Shows "Connect Apple Health" in the day menu.
    var canConnectHealth: Bool = false
    var onWorkoutClosed: (HealthWorkoutRequest?) -> Void = { _ in }
    var onConnectHealth: () -> Void = {}
    var onHealthNotNow: () -> Void = {}

    private var shouldGatePro: Bool {
        !monetizationState.isPro
    }

    /// `trainingDay` while it still exists. The list header can render from an older copy of
    /// this view after a delete, so every read below goes through these two.
    private var shownDay: TrainingDay? { HomeLive.day(trainingDay) }
    /// `exercises` without deleted or detached rows.
    private var shownExercises: [TrainingExercise] {
        shownDay == nil ? [] : HomeLive.exercises(exercises)
    }

    // callbacks
    /// The second value is the exercise being updated; nil adds a new exercise.
    var onSubmitDefaultExercise: (DefaultExerciseSubmitResult, TrainingExercise?) -> Void = { _, _ in }
    var onSubmitLadderExercise: (LadderExerciseSubmitResult) -> Void = { _ in }
    /// The second value is the exercise being updated; nil adds a new exercise.
    var onSubmitSimpleExercise: (SimpleExerciseSubmitResult, TrainingExercise?) -> Void = { _, _ in }

    var onDeleteTrainingDay: (TrainingDay) -> Void = { _ in }
    var onDeleteExercise: (TrainingExercise) -> Void = { _ in }
    var onDeleteExercises: ([TrainingExercise]) -> Void = { _ in }
    var onMoveCards: (IndexSet, Int) -> Void = { _, _ in }
    var saveAsPreset: (TrainingDay, SaveAsPresetSubmitResult) -> Void = {
        _,
        _ in
    }
    var saveChanges: () -> Void = {}
    var onIncrementSet: (TrainingExercise) -> Void = { _ in }
    var onDecrementSet: (TrainingExercise) -> Void = { _ in }
    /// Progress suggestions to show, keyed by `WorkoutCard.id`.
    var suggestions: [PersistentIdentifier: ProgressSuggestion] = [:]
    var onApplySuggestion: (ProgressSuggestion, WorkoutCard) -> Void = { _, _ in }
    var onDismissSuggestion: (WorkoutCard) -> Void = { _ in }
    /// A new value opens the workout screen of the shown day (Plans, "Do it today").
    var openWorkoutRequest: UUID?
    /// The program band above the day header; nil hides it.
    var programBand: ProgramBandModel?
    /// Whether an enrollment is shown; nil while unknown. Only false offers a program on an
    /// empty today.
    var hasProgram: Bool?
    var onOpenProgram: () -> Void = {}
    var onOpenFirstProgram: () -> Void = {}
    var onSeeAllPrograms: () -> Void = {}

    /// Today, nothing planned, no program: the empty state offers the first program.
    private var offersProgram: Bool {
        hasProgram == false && shownExercises.isEmpty && Calendar.current.isDateInToday(selectedDate)
    }

    /// The form values of the exercise to update; nil for a new exercise.
    static func editFields(for exercise: TrainingExercise?) -> DefaultExerciseFormResult? {
        guard let exercise else { return nil }
        return DefaultExerciseFormResult(
            name: exercise.name,
            reps: exercise.reps,
            sets: exercise.sets,
            rest: exercise.rest
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Live days only: the strip must never read a deleted day.
            WeekSwiper(selectedDate: $selectedDate, trainingDays: trainingDays.filter(HomeLive.isLive))
                // Seven fixed columns: past this size the dates no longer fit.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(maxWidth: ParkTheme.columnWidth)

            if let trainingDay = shownDay, !shownExercises.isEmpty {
                ExercisesList(
                    exercises: shownExercises,
                    onDeleteExercise: onDeleteExercise,
                    onDeleteExercises: onDeleteExercises,
                    onUpdateExercise: { exercise in
                        activeSheet = .exercise(editing: exercise)
                    },
                    onMoveCards: onMoveCards,
                    onIncrementSet: onIncrementSet,
                    onDecrementSet: onDecrementSet,
                    onAddExercise: { activeSheet = .exercise(editing: nil) },
                    suggestions: suggestions,
                    onApplySuggestion: onApplySuggestion,
                    onDismissSuggestion: onDismissSuggestion
                ) {
                    VStack(spacing: ParkTheme.margin) {
                        dayHeader(trainingDay: trainingDay)
                        startWorkoutButton
                    }
                }
            } else {
                VStack(spacing: 0) {
                    dayHeader(trainingDay: shownDay)
                        .padding(.horizontal, ParkTheme.margin)
                        .padding(.top, ParkTheme.grid)

                    if offersProgram, let program = ProgramCatalog.program(id: ProgramCatalog.recommendedFirstProgramID) {
                        ScrollView {
                            EmptyDayProgramOffer(
                                program: program,
                                onOpenProgram: onOpenFirstProgram,
                                onSeeAllPrograms: onSeeAllPrograms,
                                onPlanOwnDay: { activeSheet = .exercise(editing: nil) }
                            )
                            .padding(.horizontal, ParkTheme.margin)
                            .padding(.top, ParkTheme.margin)
                            .padding(.bottom, ParkTheme.margin * 2)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    } else if shownDay != nil {
                        Empty(
                            text: "No exercises yet",
                            btnText: "Add exercise"
                        ) {
                            activeSheet = .exercise(editing: nil)
                        }
                    } else {
                        Empty(
                            text: "No training yet",
                            btnText: "Create training"
                        ) {
                            activeSheet = .exercise(editing: nil)
                        }
                    }
                }
                .frame(maxWidth: ParkTheme.columnWidth)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            SpeckleGround(
                base: ParkTheme.ground,
                speck: ParkTheme.speck,
                density: 0.06
            )
            // One flattened layer: the list scrolls over it without redrawing the speckles.
            .drawingGroup()
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $isShowingWorkout, onDismiss: workoutCoverDismissed) {
            if let trainingDay = shownDay {
                WorkoutScreen(day: trainingDay, viewModel: workoutViewModel, startIndex: DebugLaunch.workoutPage,
                              onClosed: onWorkoutClosed)
            }
        }
        // Cancelled when Home goes away or a newer request comes.
        .task(id: openWorkoutRequest) {
            guard openWorkoutRequest != nil else { return }
            // The tab switch and the new day's query land first; then the cover opens over Today.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            isWorkoutOpenPending = true
        }
        // Runs with the current view, so it sees the day that the request added.
        .onChange(of: isWorkoutOpenPending) { _, isPending in
            guard isPending else { return }
            isWorkoutOpenPending = false
            if shownDay != nil { isShowingWorkout = true }
        }
        .onChange(of: isShowingWorkout) { _, isShowing in
            if isShowing { isWorkoutCoverUp = true }
        }
        // The offer can arrive after the cover's dismissal callback; show it then.
        .onChange(of: isOfferingHealthConnect) { _, isOffering in
            if isOffering && !isWorkoutCoverUp { isShowingHealthSheet = true }
        }
        .sheet(isPresented: $isShowingHealthSheet, onDismiss: healthSheetDismissed) {
            HealthConnectSheet(
                onConnect: {
                    healthSheetConnects = true
                    isShowingHealthSheet = false
                },
                onNotNow: { isShowingHealthSheet = false }
            )
        }
        #if DEBUG
        .task {
            // Screenshot hook: `-workoutPage N` opens the workout on page N.
            guard DebugLaunch.workoutPage != nil else { return }
            try? await Task.sleep(for: .seconds(1))
            isShowingWorkout = trainingDay != nil
        }
        #endif
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .exercise(let editing):
                ExerciseSheet(
                    onSubmitDefaultExercise: { result in
                        onSubmitDefaultExercise(result, editing)
                        activeSheet = nil
                    },
                    onSubmitLadderExercise: { result in
                        onSubmitLadderExercise(result)
                        activeSheet = nil
                    },
                    onSubmitSimpleExercise: { result in
                        onSubmitSimpleExercise(result, editing)
                        activeSheet = nil
                    },
                    exerciseToEditFields: Self.editFields(for: editing),
                    exerciseToEditType: editing?.type,
                    exerciseToEditIsLadderRung: editing?.ladderGroupID != nil
                )
                .parkSheetDetent($exerciseDetentHeight)
            case .saveAsPreset:
                SaveAsPresetSheet(
                    onSubmit: { submitResult in
                        if let trainingDay = shownDay {
                            if shouldGatePro
                                && presetCount >= MonetizationConfig.freePresetLimit
                            {
                                activeSheet = nil
                                presentPaywall()
                                return
                            }

                            saveAsPreset(trainingDay, submitResult)
                            presentToast(
                                ToastValue(message: "Saved to my workouts"),
                            )
                            activeSheet = nil
                        }
                    }
                )
                .parkSheetDetent($saveAsPresetDetentHeight)
            case .statistics:
                TrainingStatisticsSheet(exercises: shownExercises)
                    .parkSheetDetent($statisticsDetentHeight)
            }
        }
    }
}

extension HomeContent {
    /// The Health sheet waits for the workout cover to finish leaving, so the two never overlap.
    private func workoutCoverDismissed() {
        isWorkoutCoverUp = false
        if isOfferingHealthConnect { isShowingHealthSheet = true }
    }

    /// Runs after the sheet has left, so the system Health sheet does not collide with it.
    private func healthSheetDismissed() {
        if healthSheetConnects {
            healthSheetConnects = false
            onConnectHealth()
        } else if isOfferingHealthConnect {
            onHealthNotNow()
        }
    }

    /// The program band, the day header, then the GtG strip while a GtG plan is active and the
    /// selected day is today.
    @ViewBuilder
    func dayHeader(trainingDay: TrainingDay?) -> some View {
        VStack(spacing: 12) {
            if let programBand {
                ProgramBand(model: programBand, action: onOpenProgram)
            }
            dayTitle(trainingDay: trainingDay)
            if !gtgPlans.isEmpty && Calendar.current.isDateInToday(selectedDate) {
                GtgTodayStrip(plans: gtgPlans, now: gtgNow, onLog: onGtgLog, onOpen: onOpenGtg)
            }
        }
    }

    /// Title row with the day menu (Save as my workout, statistics, delete day) and the Pro chip.
    @ViewBuilder
    private func dayTitle(trainingDay: TrainingDay?) -> some View {
        let trainingDay = HomeLive.day(trainingDay)
        let exercises = shownExercises
        let hasExercises = !exercises.isEmpty
        TrainingDayHeader(
            summary: hasExercises ? HomeSummary.daySummary(for: exercises) : nil,
            // The same rule as `TrainingDay.status == .completed`, on live rows only.
            isComplete: hasExercises && exercises.allSatisfy { $0.setsDone >= $0.sets }
        ) {
            ProIndicator(
                monetizationState: monetizationState,
                presentPaywall: presentPaywall
            )
            if let trainingDay = trainingDay {
                dayMenu(trainingDay: trainingDay)
            }
        }
    }

    private func dayMenu(trainingDay: TrainingDay) -> some View {
        Menu {
            Button(
                action: { activeSheet = .saveAsPreset }
            ) {
                Label("Save as my workout", systemImage: "plus")
            }
            Button(
                action: {
                    if shouldGatePro {
                        presentPaywall()
                    } else {
                        activeSheet = .statistics
                    }
                }
            ) {
                Label(
                    shouldGatePro
                        ? "Pro statistics" : "Show statistics",
                    systemImage: shouldGatePro
                        ? "lock.fill" : "chart.bar"
                )
            }
            .disabled(shownExercises.isEmpty)
            if canConnectHealth {
                Button(action: onConnectHealth) {
                    Label("Connect Apple Health", systemImage: "heart")
                }
            }
            Button(
                role: .destructive,
                action: { onDeleteTrainingDay(trainingDay) }
            ) {
                Label("Delete training day", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.bold))
                .foregroundStyle(ParkTheme.text)
                .frame(width: 34, height: 34)
                .background(ParkTheme.surface, in: Circle())
                .overlay(Circle().strokeBorder(ParkTheme.rule, lineWidth: 1))
                .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Day actions")
    }

    /// Full-width ink button (chalk in dark) with a lime play glyph.
    var startWorkoutButton: some View {
        Button {
            isShowingWorkout = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .foregroundStyle(ParkTheme.inverseAccent)
                    .accessibilityHidden(true)
                Text("Start workout")
                    .foregroundStyle(ParkTheme.onInverse)
            }
            .font(ParkTheme.label(.headline, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct Empty: View {
    var text: String
    var btnText: String
    var btnAction: () -> Void = {}

    var body: some View {
        VStack(spacing: ParkTheme.margin) {
            StationChip(station: .steel, icon: .reps, size: 76)

            Text(text)
                .font(ParkTheme.label(.headline, weight: .semibold))
                .foregroundStyle(ParkTheme.text)
                .multilineTextAlignment(.center)

            Button(action: btnAction) {
                HStack(spacing: ParkTheme.grid) {
                    Image(systemName: "plus")
                        .font(.body.weight(.bold))
                        .foregroundStyle(ParkTheme.inverseAccent)
                    Text(btnText)
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.onInverse)
                }
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .background(ParkTheme.inverse, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 42)
        .padding(.horizontal, ParkTheme.margin)
    }
}

#if DEBUG
private struct HomePreview: View {
    enum Sample { case sketch, empty, noTraining, long }
    let sample: Sample

    @State private var selectedDate = Date().startOfDay
    @State private var container = WorkoutPreviewData.container()

    var body: some View {
        let context = container.mainContext
        let day: TrainingDay? = switch sample {
        case .sketch: HomePreviewData.day(in: context)
        case .long: HomePreviewData.longDay(in: context)
        case .empty: { let d = TrainingDay(date: Date().startOfDay); context.insert(d); return d }()
        case .noTraining: nil
        }
        let workoutViewModel = WorkoutPreviewData.viewModel(context: context, suite: "preview.home")
        HomeContent(
            selectedDate: $selectedDate,
            workoutViewModel: workoutViewModel,
            isLoading: false,
            trainingDay: day,
            trainingDays: day.map { [$0] } ?? [],
            exercises: day?.exercises.sorted { $0.order < $1.order } ?? [],
            presetCount: 0,
            monetizationState: MonetizationState(isLoading: false)
        )
    }
}

#Preview("Home, light") {
    HomePreview(sample: .sketch)
        .environment(\.colorScheme, .light)
}

#Preview("Home, dark") {
    HomePreview(sample: .sketch)
        .environment(\.colorScheme, .dark)
}

#Preview("Home, empty day") {
    HomePreview(sample: .empty)
}

#Preview("Home, no training") {
    HomePreview(sample: .noTraining)
        .environment(\.colorScheme, .dark)
}

#Preview("Home, 10 long names") {
    HomePreview(sample: .long)
}
#endif

/// Debug-only launch options for screenshots. Always nil in release builds.
enum DebugLaunch {
    static var workoutPage: Int? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-workoutPage"), args.indices.contains(i + 1) {
            return Int(args[i + 1])
        }
        #endif
        return nil
    }
}

#if DEBUG
extension DebugLaunch {
    /// Screenshot hook: `-seedCompleteProgram` adds a First pull-up enrollment that started
    /// seven weeks ago (the program's six weeks plus one) with every session done, so Today
    /// shows "Program complete". It seeds only when the store has no enrollment yet. Compiled
    /// out of release builds.
    static func seedCompleteProgramIfAsked(in context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains("-seedCompleteProgram"),
              (try? context.fetchCount(FetchDescriptor<ProgramEnrollment>())) == 0,
              let program = ProgramCatalog.program(id: ProgramCatalog.recommendedFirstProgramID),
              let start = Calendar.current.date(byAdding: .day, value: -7 * (program.weeks + 1), to: Date())
        else { return }
        do {
            let service = ProgramService(context: context, now: { start })
            let enrollment = try service.start(program, weekdays: [1, 3, 5])
            for row in try ProgramService.taggedRows(of: enrollment, in: context) {
                row.setsDone = row.sets
            }
            try context.save()
        } catch {
            context.rollback()
        }
    }
}
#endif
