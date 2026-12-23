import SwiftData
import SwiftUI
import Toasts

/// Title row of a Plans section: the Anton title on the left, a note or an action on the right.
struct PlansSectionTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: ParkTheme.grid) {
            Text(title.uppercased())
                .font(ParkTheme.display(22, relativeTo: .title2))
                .foregroundStyle(ParkTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: ParkTheme.minTap)
    }
}

extension PlansSectionTitle where Trailing == Text {
    /// A title with a short note on the right, e.g. "Programs" and "4–8 weeks".
    init(title: String, note: String) {
        self.title = title
        self.trailing = Text(note)
            .font(ParkTheme.label(.footnote, weight: .semibold))
            .foregroundStyle(ParkTheme.secondaryText)
    }
}

/// The Plans tab: programs (several weeks), ready workouts (one session) and the user's own
/// workouts (presets), top to bottom in one list.
struct Plans: View {
    @Environment(\.presentToast) private var presentToast

    @ObservedObject var presetsViewModel: PresetsViewModel
    /// The program and ready-workout screens start programs and add workouts through it.
    @ObservedObject var programService: ProgramService
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    /// After "Start program": the caller empties `path` and shows today.
    var onProgramStarted: () -> Void = {}
    /// After "Do it today": the caller shows today and opens the workout screen.
    var openWorkoutToday: () -> Void = {}
    @Binding var path: [PlansRoute]

    @Query(sort: [SortDescriptor(\Preset.order)]) private var presets: [Preset]

    @State private var searchText = ""
    @State private var isShowingPresetSheet = false
    @State private var presetToUpdate: Preset?
    @State private var presetSheetHeight: CGFloat = 0

    /// Rows of ready workouts take the station colours in this order.
    private static let workoutStations: [StationColor] = [.orange, .green, .lime]

    private var isPro: Bool { monetizationState.isPro }

    private var sections: (programs: [Program], workouts: [PlanWorkout]) {
        PlansSections.make(isPro: isPro)
    }

    private func isLocked(_ isFree: Bool) -> Bool {
        // While entitlements load, nothing shows as locked, so a Pro user never sees a flash of chips.
        !monetizationState.isLoading && PlansSections.isLocked(isFree: isFree, isPro: isPro)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                programsSection
                workoutsSection
                PresetsSection(
                    presets: presets,
                    searchText: $searchText,
                    onNew: newPreset,
                    onEdit: { preset in
                        presetToUpdate = preset
                        isShowingPresetSheet = true
                    },
                    onDelete: { presetsViewModel.deletePreset(preset: $0) },
                    onReorder: { presetsViewModel.updatePresetOrder(presets: $0) }
                )
            }
            .listStyle(.insetGrouped)
            // Fixed side margins: the programs carousel pads its content by the same amount.
            .listSectionMargins(.horizontal, ParkTheme.margin)
            .listSectionSpacing(ParkTheme.margin)
            .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
            .contentMargins(.bottom, ParkTheme.margin * 2, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background {
                SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck, density: 0.06)
                    // One flattened layer: the list scrolls over it without redrawing the speckles.
                    .drawingGroup()
                    .ignoresSafeArea()
            }
            // Hidden, but pushed screens read it as the back button title.
            .navigationTitle("Plans")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PlansRoute.self, destination: destination)
            .sheet(isPresented: $isShowingPresetSheet) {
                PresetSheet(
                    presetToUpdate: presetToUpdate,
                    onSubmit: { result in
                        if let presetToUpdate {
                            presetsViewModel.updatePreset(presetToUpdate: presetToUpdate, result: result)
                        } else {
                            presetsViewModel.createPreset(result: result)
                        }
                        isShowingPresetSheet = false
                    }
                )
                .presentationDragIndicator(.visible)
                .parkSheetDetent($presetSheetHeight)
                .onDisappear { presetToUpdate = nil }
            }
        }
    }

    // MARK: - Sections

    private var programsSection: some View {
        Section {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(sections.programs) { program in
                        NavigationLink(value: PlansRoute.program(program.id)) {
                            ProgramCard(program: program, isLocked: isLocked(program.isFree))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("program_\(program.id)")
                    }
                }
                .scrollTargetLayout()
            }
            // The section has no side margins, so cards scroll to the screen edges;
            // the first card still lines up with the other sections.
            .contentMargins(.horizontal, ParkTheme.margin, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        } header: {
            VStack(alignment: .leading, spacing: ParkTheme.margin) {
                Text("PLANS")
                    .font(ParkTheme.display(34, relativeTo: .largeTitle))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                PlansSectionTitle(title: "Programs", note: "4–8 weeks")
            }
            .textCase(nil)
            .listRowInsets(EdgeInsets())
            .padding(.horizontal, ParkTheme.margin)
        }
        .listSectionMargins(.horizontal, 0)
    }

    private var workoutsSection: some View {
        Section {
            ForEach(Array(sections.workouts.enumerated()), id: \.element.id) { index, workout in
                NavigationLink(value: PlansRoute.workout(workout.id)) {
                    PlanWorkoutRow(
                        workout: workout,
                        station: Self.workoutStations[index % Self.workoutStations.count],
                        isLocked: isLocked(workout.isFree)
                    )
                }
                .listRowBackground(ParkTheme.surface)
                .listRowSeparatorTint(ParkTheme.rule)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                .accessibilityIdentifier("workout_\(workout.id)")
            }
        } header: {
            PlansSectionTitle(title: "Workouts", note: "one session")
                .textCase(nil)
                .listRowInsets(EdgeInsets())
        }
    }

    // MARK: - Actions

    /// The free plan keeps its preset limit: past it, "+ New" opens the paywall.
    private func newPreset() {
        if !isPro && presets.count >= MonetizationConfig.freePresetLimit {
            presentPaywall()
        } else {
            presetToUpdate = nil
            isShowingPresetSheet = true
        }
    }

    // MARK: - Destinations

    @ViewBuilder
    private func destination(_ route: PlansRoute) -> some View {
        switch route {
        case .program(let id):
            if let program = ProgramCatalog.program(id: id) {
                ProgramScreen(
                    program: program,
                    mode: .browse,
                    programService: programService,
                    monetizationState: monetizationState,
                    presentPaywall: presentPaywall,
                    onStarted: onProgramStarted
                )
            }
        case .workout(let id):
            if let workout = ProgramCatalog.workout(id: id) {
                PlanWorkoutScreen(
                    workout: workout,
                    station: station(of: workout),
                    programService: programService,
                    monetizationState: monetizationState,
                    presetCount: presets.count,
                    presentPaywall: presentPaywall,
                    openWorkoutToday: openWorkoutToday
                )
            }
        case .myWorkout(let id):
            if let preset = presets.first(where: { $0.persistentModelID == id }) {
                presetScreen(preset)
            }
        }
    }

    /// The colour of the workout's row in the list.
    private func station(of workout: PlanWorkout) -> StationColor {
        let index = sections.workouts.firstIndex { $0.id == workout.id } ?? 0
        return Self.workoutStations[index % Self.workoutStations.count]
    }

    private func presetScreen(_ preset: Preset) -> some View {
        PresetScreen(
            preset: preset,
            addDefaultExerciseToPreset: { result, preset in
                presetsViewModel.addDefaultExerciseToPreset(exerciseFormResult: result, preset: preset)
            },
            addLadderExerciseToPreset: { result, preset in
                presetsViewModel.addLadderExerciseToPreset(exerciseFormResult: result, preset: preset)
            },
            addSimpleExerciseToPreset: { result, preset in
                presetsViewModel.addSimpleExerciseToPreset(exerciseFormResult: result, preset: preset)
            },
            deleteExerciseFromPreset: { presetsViewModel.deleteExercise(exercise: $0) },
            createTrainingDayFromPreset: createTrainingDay,
            updatePresetExercisesOrder: { presetsViewModel.updatePresetExercisesOrder(presetExercises: $0) },
            saveChanges: { presetsViewModel.saveChanges() }
        )
    }

    private func createTrainingDay(on date: Date, from preset: Preset) {
        Task {
            try await presentToast(
                message: "Loading...",
                task: {
                    try await presetsViewModel.createTrainingDayFromPreset(date: date, preset: preset)
                },
                onSuccess: { _ in
                    ToastValue(
                        icon: Image(systemName: "checkmark.circle"),
                        message: "Training day has been created"
                    )
                },
                onFailure: { _ in
                    ToastValue(
                        icon: Image(systemName: "xmark.circle"),
                        message: "Training day already exists"
                    )
                }
            )
        }
    }
}
