//
//  RecordSheet.swift
//  Workout__iOS
//

import SwiftUI

struct RecordSubmitResult {
    let exercise: String
    let count: Int
    let units: RecordUnit
}

struct RecordSheet: View {
    var onSubmit: (RecordSubmitResult) -> Void = { _ in }
    var recordToUpdate: RecordModel?

    // fields
    @State private var exercise: String = ""
    @State private var count: String = ""
    @State private var units: RecordUnit = .reps

    // errors
    @State private var exerciseError: String?
    @State private var countError: String?

    private func validateAndSubmit() {
        let validName = FormValidation.name(exercise)
        let validCount = FormValidation.positiveInt(count)

        exerciseError = validName == nil ? FormValidation.emptyMessage : nil
        countError = validCount == nil ? FormValidation.positiveMessage : nil

        guard let validName, let validCount else { return }
        onSubmit(RecordSubmitResult(exercise: validName, count: validCount, units: units))
    }

    private func fill(from item: RecordModel) {
        exercise = item.exercise
        count = String(item.count)
        units = item.unit
    }

    var body: some View {
        ParkSheet(
            title: recordToUpdate != nil ? "Update record" : "Add new record",
            confirmTitle: recordToUpdate != nil ? "Update" : "Create",
            onConfirm: validateAndSubmit
        ) {
            ParkField(
                "Exercise",
                text: $exercise,
                error: $exerciseError,
                onValueChange: { newValue in
                    exerciseError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                }
            )

            ParkField(
                "Count",
                text: $count,
                error: $countError,
                keyboard: .numberPad,
                inputFilter: { $0.filter { $0.isNumber } },
                onValueChange: { newValue in
                    countError = newValue.isEmpty || FormValidation.positiveInt(newValue) != nil
                        ? nil : FormValidation.positiveMessage
                }
            )

            UnitPicker(
                selection: $units,
                options: [RecordUnit.reps, .sec, .min, .km].map { ($0, getRecordUnitName(unit: $0)) }
            )
        }
        .onAppear {
            if let recordToUpdate { fill(from: recordToUpdate) }
        }
        .onChange(of: recordToUpdate) { _, newValue in
            if let newValue { fill(from: newValue) }
        }
    }
}

#Preview("RecordSheet light") {
    RecordSheet().preferredColorScheme(.light)
}

#Preview("RecordSheet dark") {
    RecordSheet().preferredColorScheme(.dark)
}
