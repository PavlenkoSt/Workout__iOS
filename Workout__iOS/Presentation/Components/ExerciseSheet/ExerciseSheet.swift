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

    var body: some View {
        VStack {
            VStack(spacing: 16) {
                Text(isEditing ? "Update exercise" : "Add exercise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)

                HStack {
                    Text("Exercise Type")

                    Spacer()

                    Picker("Exercise type", selection: $exerciseType) {
                        Text("Dynamic").tag(ExerciseType.dynamic)
                        Text("Static").tag(ExerciseType.staticType)

                        if exerciseToEditFields == nil || exerciseToEditType == .ladder {
                            Text("Ladder").tag(ExerciseType.ladder)
                        }

                        Text("Warmup").tag(ExerciseType.warmup)
                        Text("Handbalance session").tag(
                            ExerciseType.handBalanceSession
                        )
                        Text("Flexibility session").tag(
                            ExerciseType.flexibilitySession
                        )
                    }
                    .disabled(isTypeLocked)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .frame(minHeight: 50)
                .background(.white)
                .roundedBorder()
            }

            // spacer equal to error fields in forms
            Text(" ").font(.caption)

            switch Self.formKind(for: exerciseType, isEditing: isEditing) {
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
                    saveBtnText: saveBtnText,
                    exerciseToEditFields: exerciseToEditFields,
                    savedSeed: $savedSeed
                )
            case .newLadder:
                LadderExerciseForm(
                    onSubmit: {
                        result in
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
                    saveBtnText: saveBtnText,
                    savedSeed: $savedSeed,
                )
            case .simple:
                Button(saveBtnText) {
                    onSubmitSimpleExercise(
                        SimpleExerciseSubmitResult(exerciseType: exerciseType)
                    )
                }
                .parkProminentButton()
                .onAppear {
                    savedSeed = ExerciseFormSeed()
                }
            }
        }
        .padding(16)
    }
}

#Preview {
    ExerciseSheet()
}
