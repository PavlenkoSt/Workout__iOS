//
//  GoalSheet.swift
//  Workout__iOS
//

import SwiftUI

struct GoalSubmitResult {
    let name: String
    let targetCount: Int
    let units: GoalUnit
}

struct GoalSheet: View {
    var onSubmit: (GoalSubmitResult) -> Void = { _ in }
    var goalToUpdate: Goal?

    // fields
    @State private var name: String = ""
    @State private var count: String = ""
    @State private var units: GoalUnit = .reps

    // errors
    @State private var nameError: String?
    @State private var countError: String?

    private func validateAndSubmit() {
        let validName = FormValidation.name(name)
        let validCount = FormValidation.positiveInt(count)

        nameError = validName == nil ? FormValidation.emptyMessage : nil
        countError = validCount == nil ? FormValidation.positiveMessage : nil

        guard let validName, let validCount else { return }
        onSubmit(GoalSubmitResult(name: validName, targetCount: validCount, units: units))
    }

    private func fill(from item: Goal) {
        name = item.name
        count = String(item.targetCount)
        units = item.unit
    }

    var body: some View {
        ParkSheet(
            title: goalToUpdate != nil ? "Update goal" : "Add new goal",
            confirmTitle: goalToUpdate != nil ? "Update" : "Create",
            onConfirm: validateAndSubmit
        ) {
            ParkField(
                "Exercise",
                text: $name,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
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
                options: [GoalUnit.reps, .sec, .min, .km].map { ($0, getGoalUnitName(unit: $0)) }
            )
        }
        .onAppear {
            if let goalToUpdate { fill(from: goalToUpdate) }
        }
        .onChange(of: goalToUpdate) { _, newValue in
            if let newValue { fill(from: newValue) }
        }
    }
}

#Preview("GoalSheet light") {
    GoalSheet().preferredColorScheme(.light)
}

#Preview("GoalSheet dark") {
    GoalSheet().preferredColorScheme(.dark)
}
