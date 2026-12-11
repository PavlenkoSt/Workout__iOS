//
//  DefaultExerciseForm.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 09.12.2025.
//

import SwiftUI

struct LadderExerciseForm: View {
    var onSubmit: (LadderExerciseSubmitResult) -> Void = { _ in }

    /// The sheet's pinned confirm button calls `submitter.submit`; the form registers it on appear.
    var submitter: FormSubmitter?

    @Binding var savedSeed: ExerciseFormSeed

    // fields
    @State private var exerciseName: String = ""
    @State private var from: String = ""
    @State private var to: String = ""
    @State private var step: String = "1"
    @State private var rest: String = "120"

    // errors
    @State private var nameError: String?
    @State private var fromError: String?
    @State private var toError: String?
    @State private var stepError: String?
    @State private var restError: String?

    enum LadderField { case from, to, step, rest }

    /// Field errors for a new ladder. Empty when the input is valid.
    static func validate(from: String, to: String, step: String, rest: String) -> [LadderField: String] {
        var errors: [LadderField: String] = [:]
        let fromInt = FormValidation.positiveInt(from)
        let toInt = FormValidation.positiveInt(to)
        if fromInt == nil { errors[.from] = FormValidation.positiveMessage }
        if toInt == nil {
            errors[.to] = FormValidation.positiveMessage
        } else if let fromInt, let toInt, toInt == fromInt {
            errors[.to] = "Must differ from From"
        }
        if FormValidation.positiveInt(step) == nil { errors[.step] = FormValidation.positiveMessage }
        if FormValidation.positiveInt(rest) == nil { errors[.rest] = FormValidation.positiveMessage }
        return errors
    }

    private func validateAndSubmit() {
        let name = FormValidation.name(exerciseName)
        nameError = name == nil ? FormValidation.emptyMessage : nil
        let errors = Self.validate(from: from, to: to, step: step, rest: rest)
        fromError = errors[.from]
        toError = errors[.to]
        stepError = errors[.step]
        restError = errors[.rest]

        guard let name, errors.isEmpty,
            let fromInt = Int(from), let toInt = Int(to), let stepInt = Int(step), let restInt = Int(rest)
        else { return }
        onSubmit(LadderExerciseSubmitResult(name: name, from: fromInt, to: toInt, step: stepInt, rest: restInt))
    }

    private func positiveError(_ value: String) -> String? {
        value.isEmpty || FormValidation.positiveInt(value) != nil ? nil : FormValidation.positiveMessage
    }

    /// Clears or sets the "to" error live from the current "from" and "to" text.
    private func revalidateTo() {
        toError = to.isEmpty ? nil : Self.validate(from: from.isEmpty ? "1" : from, to: to, step: "1", rest: "1")[.to]
    }

    var body: some View {
        VStack(spacing: 0) {
            ParkField(
                "Exercise",
                text: $exerciseName,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                }
            )

            HStack(alignment: .top, spacing: 12) {
                ParkField(
                    "From",
                    text: $from,
                    error: $fromError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { newValue in
                        fromError = positiveError(newValue)
                        revalidateTo()
                    }
                )

                ParkField(
                    "To",
                    text: $to,
                    error: $toError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { _ in revalidateTo() }
                )
            }

            HStack(alignment: .top, spacing: 12) {
                ParkField(
                    "Step",
                    text: $step,
                    error: $stepError,
                    keyboard: .numberPad,
                    inputFilter: { $0.filter { $0.isNumber } },
                    onValueChange: { stepError = positiveError($0) }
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
            if let savedName = savedSeed.name {
                exerciseName = savedName
            }

            if let savedReps = savedSeed.reps {
                from = savedReps
            }
        }
    }
}

#Preview {
    @Previewable @State var seed: ExerciseFormSeed = ExerciseFormSeed()

    LadderExerciseForm(
        onSubmit: { _ in },
        savedSeed: $seed
    )
}
