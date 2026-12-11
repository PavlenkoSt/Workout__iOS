//
//  PresetSheet.swift
//  Workout__iOS
//

import SwiftUI

struct PresetSubmitResult {
    let name: String
}

struct PresetSheet: View {
    @State private var name: String = ""
    @State private var nameError: String? = nil

    var presetToUpdate: Preset? = nil
    var onSubmit: (PresetSubmitResult) -> Void = { _ in }

    private func validateAndSubmit() {
        let validName = FormValidation.name(name)
        nameError = validName == nil ? FormValidation.emptyMessage : nil
        guard let validName else { return }
        onSubmit(PresetSubmitResult(name: validName))
    }

    var body: some View {
        ParkSheet(
            title: presetToUpdate != nil ? "Update preset" : "Add new preset",
            confirmTitle: presetToUpdate != nil ? "Update" : "Create",
            onConfirm: validateAndSubmit
        ) {
            ParkField(
                "Name",
                text: $name,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                }
            )
        }
        .onAppear {
            if let presetToUpdate { name = presetToUpdate.name }
        }
        .onChange(of: presetToUpdate) { _, newValue in
            if let newValue { name = newValue.name }
        }
    }
}

#Preview("PresetSheet light") {
    PresetSheet().preferredColorScheme(.light)
}

#Preview("PresetSheet dark") {
    PresetSheet().preferredColorScheme(.dark)
}
