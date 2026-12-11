//
//  ExerciseSheet.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 09.12.2025.
//

import SwiftUI

struct DefaultExerciseSubmitResult {
    let exerciseType: ExerciseType
    let name: String
    let reps: Int
    let sets: Int
    let rest: Int
}

struct LadderExerciseSubmitResult {
    let name: String
    let from: Int
    let to: Int
    let step: Int
    let rest: Int
}

struct ExerciseFormSeed {
    var name: String? = ""
    var reps: String? = ""
}

/// Lets the sheet's pinned confirm button run the validate-and-submit of the form that owns the fields.
final class FormSubmitter {
    var submit: () -> Void = {}
}

struct SimpleExerciseSubmitResult {
    let exerciseType: ExerciseType
}

struct ExerciseSheet: View {
    var onSubmitDefaultExercise: (DefaultExerciseSubmitResult) -> Void = { _ in
    }
    var onSubmitLadderExercise: (LadderExerciseSubmitResult) -> Void = { _ in }
    var onSubmitSimpleExercise: (SimpleExerciseSubmitResult) -> Void = { _ in }

    var exerciseToEditFields: DefaultExerciseFormResult?
    /// Type of the exercise being edited. The sheet starts on it, so a save keeps the type.
    var exerciseToEditType: ExerciseType?
    /// The edited exercise is a rung of a ladder (it has a ladder group).
    var exerciseToEditIsLadderRung: Bool

    init(
        onSubmitDefaultExercise: @escaping (DefaultExerciseSubmitResult) -> Void = { _ in },
        onSubmitLadderExercise: @escaping (LadderExerciseSubmitResult) -> Void = { _ in },
        onSubmitSimpleExercise: @escaping (SimpleExerciseSubmitResult) -> Void = { _ in },
        exerciseToEditFields: DefaultExerciseFormResult? = nil,
        exerciseToEditType: ExerciseType? = nil,
        exerciseToEditIsLadderRung: Bool = false
    ) {
        self.onSubmitDefaultExercise = onSubmitDefaultExercise
        self.onSubmitLadderExercise = onSubmitLadderExercise
        self.onSubmitSimpleExercise = onSubmitSimpleExercise
        self.exerciseToEditFields = exerciseToEditFields
        self.exerciseToEditType = exerciseToEditType
        self.exerciseToEditIsLadderRung = exerciseToEditIsLadderRung
        _exerciseType = State(initialValue: Self.initialExerciseType(editing: exerciseToEditType))
    }

    /// The picker starts on the edited exercise's type; a new exercise starts on `.dynamic`.
    static func initialExerciseType(editing type: ExerciseType?) -> ExerciseType {
        type ?? .dynamic
    }

    enum FormKind: Equatable {
        /// Name, reps, sets, rest. Also edits one ladder rung.
        case setsAndReps
        /// From, to, step, rest: creates a new ladder.
        case newLadder
        /// No fields (warmup and sessions).
        case simple
    }

    /// The form for `type`. Editing a ladder edits the tapped rung, so it uses the sets-and-reps
    /// form and keeps `.ladder` as the submitted type.
    static func formKind(for type: ExerciseType, isEditing: Bool) -> FormKind {
        switch type {
        case .dynamic, .staticType: return .setsAndReps
        case .ladder: return isEditing ? .setsAndReps : .newLadder
        case .warmup, .flexibilitySession, .handBalanceSession: return .simple
        }
    }

    /// A ladder rung stays a ladder rung: its type cannot change in the edit sheet.
    private var isTypeLocked: Bool {
        isEditing && (exerciseToEditIsLadderRung || exerciseToEditType == .ladder)
    }

    var isEditing: Bool {
        return exerciseToEditFields != nil
    }

    var saveBtnText: String {
        if isEditing {
            return "Update"
        } else {
            return "Add"
        }
    }

    @State private var exerciseType: ExerciseType = .dynamic
    @State private var savedSeed: ExerciseFormSeed = ExerciseFormSeed()
    @State private var submitter = FormSubmitter()

    private var typeOptions: [ExerciseType] {
        var options: [ExerciseType] = [.dynamic, .staticType]
        if exerciseToEditFields == nil || exerciseToEditType == .ladder {
            options.append(.ladder)
        }
        options += [.warmup, .handBalanceSession, .flexibilitySession]
        return options
    }

    private var formKind: FormKind {
        Self.formKind(for: exerciseType, isEditing: isEditing)
    }

    var body: some View {
        // The confirm button is pinned under the scroll view, so it stays above the keyboard. The
        // simple kind has no fields and submits at once. The other kinds run the validate-and-submit
        // that their form registered on `submitter`, because the form owns the field state.
        ParkSheet(
            title: isEditing ? "Update exercise" : "Add exercise",
            confirmTitle: saveBtnText,
            onConfirm: {
                if formKind == .simple {
                    onSubmitSimpleExercise(SimpleExerciseSubmitResult(exerciseType: exerciseType))
                } else {
                    submitter.submit()
                }
            }
        ) {
            ExerciseTypePicker(
                selection: $exerciseType,
                options: typeOptions,
                isLocked: isTypeLocked
            )
            .onChange(of: exerciseType) {
                if formKind == .simple { savedSeed = ExerciseFormSeed() }
            }

            switch formKind {
            case .setsAndReps:
                DefaultExerciseForm(
                    onSubmit: { result in
                        onSubmitDefaultExercise(
                            DefaultExerciseSubmitResult(
                                exerciseType: exerciseType,
                                name: result.name,
                                reps: result.reps,
                                sets: result.sets,
                                rest: result.rest
                            )
                        )
                    },
                    submitter: submitter,
                    repsLabel: exerciseType == .staticType ? "Seconds" : "Reps",
                    exerciseToEditFields: exerciseToEditFields,
                    savedSeed: $savedSeed
                )
            case .newLadder:
                LadderExerciseForm(
                    onSubmit: { result in
                        onSubmitLadderExercise(
                            LadderExerciseSubmitResult(
                                name: result.name,
                                from: result.from,
                                to: result.to,
                                step: result.step,
                                rest: result.rest
                            )
                        )
                    },
                    submitter: submitter,
                    savedSeed: $savedSeed
                )
            case .simple:
                EmptyView()
            }
        }
        // The submit closure and its form hold each other. Clear it so the form can free.
        .onDisappear { submitter.submit = {} }
    }
}

#Preview {
    ExerciseSheet()
}
