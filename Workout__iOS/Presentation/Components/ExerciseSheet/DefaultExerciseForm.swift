//
//  DefaultExerciseForm.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 09.12.2025.
//

import SwiftUI

struct DefaultExerciseFormResult: Equatable {
    let name: String
    let reps: Int
    let sets: Int
    let rest: Int
}

struct DefaultExerciseForm: View {
    var onSubmit: (DefaultExerciseFormResult) -> Void = { _ in }

    /// The sheet's pinned confirm button calls `submitter.submit`; the form registers it on appear.
    var submitter: FormSubmitter?
    /// "Reps", or "Seconds" for a hold.
    var repsLabel: String = "Reps"
    var exerciseToEditFields: DefaultExerciseFormResult?

    @Binding var savedSeed: ExerciseFormSeed

    // fields
    @State private var exerciseName: String = ""
    @State private var reps: String = ""
    @State private var sets: String = ""
    @State private var rest: String = "120"

    // errors
    @State private var nameError: String?
    @State private var repsError: String?
    @State private var setsError: String?
    @State private var restError: String?

    private func validateAndSubmit() {
        let name = FormValidation.name(exerciseName)
        let repsInt = FormValidation.positiveInt(reps)
        let setsInt = FormValidation.positiveInt(sets)
        let restInt = FormValidation.positiveInt(rest)

        nameError = name == nil ? FormValidation.emptyMessage : nil
        repsError = repsInt == nil ? FormValidation.positiveMessage : nil
        setsError = setsInt == nil ? FormValidation.positiveMessage : nil
        restError = restInt == nil ? FormValidation.positiveMessage : nil

        guard let name, let repsInt, let setsInt, let restInt else { return }
        onSubmit(DefaultExerciseFormResult(name: name, reps: repsInt, sets: setsInt, rest: restInt))
    }

    private func positiveError(_ value: String) -> String? {
        value.isEmpty || FormValidation.positiveInt(value) != nil ? nil : FormValidation.positiveMessage
    }

    var body: some View {
        VStack(spacing: 0) {
            ParkField(
                "Exercise",
                text: $exerciseName,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                    savedSeed.name = newValue
                }
            )

            HStack(alignment: .top, spacing: 12) {
                ParkField(
                    repsLabel,
                    text: $reps,
                    error: $repsError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { newValue in
                        repsError = positiveError(newValue)
                        savedSeed.reps = newValue
                    }
                )

                ParkField(
                    "Sets",
                    text: $sets,
                    error: $setsError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { setsError = positiveError($0) }
                )

                ParkField(
                    "Rest, s",
                    text: $rest,
                    error: $restError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { restError = positiveError($0) }
                )
            }
        }
        .onAppear {
            submitter?.submit = validateAndSubmit
            if let exerciseToEditFields = exerciseToEditFields {
                exerciseName = exerciseToEditFields.name
                reps = String(exerciseToEditFields.reps)
                sets = String(exerciseToEditFields.sets)
                rest = String(exerciseToEditFields.rest)
            }

            if let savedName = savedSeed.name, savedSeed.name != "",
                savedSeed.name != nil
            {
                exerciseName = savedName
            }

            if let savedReps = savedSeed.reps, savedSeed.reps != "",
                savedSeed.reps != nil
            {
                reps = savedReps
            }
        }.onChange(of: exerciseToEditFields) { oldValue, newValue in
            if let exerciseToEditFields = newValue {
                exerciseName = exerciseToEditFields.name
                reps = String(exerciseToEditFields.reps)
                sets = String(exerciseToEditFields.sets)
                rest = String(exerciseToEditFields.rest)
            }
        }
    }
}

#Preview {
    @Previewable @State var seed = ExerciseFormSeed()

    DefaultExerciseForm(
        savedSeed: $seed
    )
}
