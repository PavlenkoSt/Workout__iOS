//
//  Home.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI
import Toasts
import _SwiftData_SwiftUI

enum HomeSheetType: Identifiable {
    case exercise
    case saveAsPreset
    case statistics

    var id: Int { hashValue }
}

struct Home: View {
    @ObservedObject var viewModel: TrainingViewModel
    let workoutViewModel: WorkoutViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}

    @State var selectedDay: Date = Date().startOfDay
    @State var exerciseToEdit: TrainingExercise? = nil

    @Query var trainingDays: [TrainingDay]
    @Query var presets: [Preset]

    var trainingDay: TrainingDay? {
        let result = trainingDays.first {
            Calendar.current.isDate($0.date, inSameDayAs: selectedDay)
        }
        return result
    }

    var exercises: [TrainingExercise] {
        return trainingDay?.exercises.sorted(by: { $0.order < $1.order }) ?? []
    }

    var body: some View {
        HomeContent(
            exerciseToEdit: $exerciseToEdit,
            selectedDate: $selectedDay,
            workoutViewModel: workoutViewModel,
            isLoading: false,
            trainingDay: trainingDay,
            trainingDays: trainingDays,
            exercises: exercises,
            presetCount: presets.count,
            monetizationState: monetizationState,
            presentPaywall: presentPaywall,
            onSubmitDefaultExercise: { result in
                if let exerciseToEdit = exerciseToEdit {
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
            onSubmitSimpleExercise: { result in
                if let exerciseToEdit = exerciseToEdit {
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
            onDecrementSet: { viewModel.decrementSet($0) }
        )
    }
}

struct HomeContent: View {
    @Environment(\.presentToast) var presentToast

    @State var activeSheet: HomeSheetType? = nil
    @State private var exerciseDetentHeight: CGFloat = 0
    @State private var saveAsPresetDetentHeight: CGFloat = 0
    @State private var isShowingWorkout = false

    @Binding var exerciseToEdit: TrainingExercise?
    @Binding var selectedDate: Date

    let workoutViewModel: WorkoutViewModel
    var isLoading: Bool
    var trainingDay: TrainingDay?
    var trainingDays: [TrainingDay]
    var exercises: [TrainingExercise]
    var presetCount: Int
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}

    private var shouldGatePro: Bool {
        !monetizationState.isPro
    }

    // callbacks
    var onSubmitDefaultExercise: (DefaultExerciseSubmitResult) -> Void = { _ in
    }
    var onSubmitLadderExercise: (LadderExerciseSubmitResult) -> Void = { _ in }
    var onSubmitSimpleExercise: (SimpleExerciseSubmitResult) -> Void = { _ in }

    var onDeleteTrainingDay: (TrainingDay) -> Void = { _ in }
    var onDeleteExercise: (TrainingExercise) -> Void = { _ in }
    var saveAsPreset: (TrainingDay, SaveAsPresetSubmitResult) -> Void = {
        _,
        _ in
    }
    var saveChanges: () -> Void = {}
    var onIncrementSet: (TrainingExercise) -> Void = { _ in }
    var onDecrementSet: (TrainingExercise) -> Void = { _ in }

    var exerciseToEditFields: DefaultExerciseFormResult? {
        if let exerciseToEdit = exerciseToEdit {
            DefaultExerciseFormResult(
                name: exerciseToEdit.name,
                reps: exerciseToEdit.reps,
                sets: exerciseToEdit.sets,
                rest: exerciseToEdit.rest
            )
        } else {
            nil
        }
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [
                    Color(.systemIndigo).opacity(0.14),
                    Color(.systemTeal).opacity(0.08),
                    Color(.systemGroupedBackground),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack {
                WeekSwiper(selectedDate: $selectedDate, trainingDays: trainingDays)

                if let trainingDay = trainingDay {
                    Menu {
                        Button(
                            action: { activeSheet = .saveAsPreset }
                        ) {
                            Label("Save as preset", systemImage: "plus")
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
                        .disabled(exercises.isEmpty)
                        Button(
                            role: .destructive,
                            action: { onDeleteTrainingDay(trainingDay) }
                        ) {
                            Label("Delete training day", systemImage: "trash")
                        }
                    } label: {
                        TrainingDayHeader(
                            selectedDate: selectedDate,
                            status: trainingDay.status
                        )
                    }
                } else {
                    TrainingDayHeader(selectedDate: selectedDate, status: nil)
                }

                if let trainingDay = trainingDay, !trainingDay.exercises.isEmpty {
                    Button {
                        isShowingWorkout = true
                    } label: {
                        Label("Start workout", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.indigo)
                    .padding(.horizontal)
                }

                if let trainingDay = trainingDay {
                    if !trainingDay.exercises.isEmpty {
                        ExercisesList(
                            selectedDate: selectedDate,
                            exercises: exercises,
                            onAddExercisePress: {
                                activeSheet = .exercise
                            },
                            onDeleteExercise: onDeleteExercise,
                            onUpdateExercise: { exercise in
                                exerciseToEdit = exercise
                                activeSheet = .exercise
                            },
                            onExercisesChanged: saveChanges,
                            onIncrementSet: onIncrementSet,
                            onDecrementSet: onDecrementSet
                        )
                    } else {
                        Empty(
                            text: "No exercises yet",
                            btnText: "Add exercise"
                        ) {
                            activeSheet = .exercise
                        }
                    }
                } else {
                    Empty(
                        text: "No training yet",
                        btnText: "Create training"
                    ) {
                        activeSheet = .exercise
                    }
                }
            }

            ProIndicator(
                monetizationState: monetizationState,
                presentPaywall: presentPaywall
            )
            .padding(16)
        }
        .fullScreenCover(isPresented: $isShowingWorkout) {
            if let trainingDay = trainingDay {
                WorkoutScreen(day: trainingDay, viewModel: workoutViewModel)
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .exercise:
                ExerciseSheet(
                    onSubmitDefaultExercise: { result in
                        onSubmitDefaultExercise(result)
                        activeSheet = nil
                    },
                    onSubmitLadderExercise: { result in
                        onSubmitLadderExercise(result)
                        activeSheet = nil
                    },
                    onSubmitSimpleExercise: { result in
                        onSubmitSimpleExercise(result)
                        activeSheet = nil
                    },
                    exerciseToEditFields: exerciseToEditFields
                )
                .presentationDetents([.height(exerciseDetentHeight)])
                .readAndBindHeight(to: $exerciseDetentHeight)
                .onDisappear {
                    exerciseToEdit = nil
                }
            case .saveAsPreset:
                SaveAsPresetSheet(
                    onSubmit: { submitResult in
                        if let trainingDay = trainingDay {
                            if shouldGatePro
                                && presetCount >= MonetizationConfig.freePresetLimit
                            {
                                activeSheet = nil
                                presentPaywall()
                                return
                            }

                            saveAsPreset(trainingDay, submitResult)
                            presentToast(
                                ToastValue(message: "Saved as preset"),
                            )
                            activeSheet = nil
                        }
                    }
                )
                .presentationDetents([.height(saveAsPresetDetentHeight)])
                .readAndBindHeight(to: $saveAsPresetDetentHeight)
            case .statistics:
                TrainingStatisticsSheet(exercises: exercises)
                    .presentationDetents([.medium])
            }
        }
    }
}

struct Empty: View {
    var text: String
    var btnText: String
    var btnAction: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.indigo)
                .frame(width: 76, height: 76)
                .background(.white.opacity(0.92), in: Circle())
                .shadow(color: .indigo.opacity(0.16), radius: 16, y: 8)

            Text(text)
                .font(.headline)
                .foregroundStyle(.primary)

            Button(btnText, systemImage: "plus") {
                btnAction()
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)

            Spacer()
        }
        .padding(.top, 42)
    }
}

#if DEBUG
#Preview {
    @Previewable @State var selectedDate = Date()
    @Previewable @State var exerciseToEdit: TrainingExercise? = nil

    let trainingDay = getTrainingDayForPreview()
    let workoutContainer = WorkoutPreviewData.container()
    let workoutViewModel = WorkoutViewModel(
        repository: TrainingRepository(context: workoutContainer.mainContext),
        restTimer: RestTimer(
            defaults: UserDefaults(suiteName: "preview")!,
            notifier: PreviewRestNotifier()
        )
    )

    HomeContent(
        exerciseToEdit: $exerciseToEdit,
        selectedDate: $selectedDate,
        workoutViewModel: workoutViewModel,
        isLoading: false,
        trainingDay: trainingDay,
        trainingDays: [],
        exercises: [
            TrainingExercise(
                name: "Pull ups",
                sets: 4,
                reps: 10,
                rest: 120,
                trainingDay: trainingDay,
                type: ExerciseType.dynamic
            )
        ],
        presetCount: 0,
        monetizationState: MonetizationState(isLoading: false)
    )
}
#endif
