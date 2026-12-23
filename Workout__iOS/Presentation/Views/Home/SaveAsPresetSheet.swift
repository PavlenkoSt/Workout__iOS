//
//  SaveAsPresetSheet.swift
//  Workout__iOS
//

import SwiftUI

struct SaveAsPresetSubmitResult {
    var name: String
}

struct SaveAsPresetSheet: View {
    @State private var name: String = ""
    @State private var nameError: String? = nil

    var onSubmit: (SaveAsPresetSubmitResult) -> Void = { _ in }

    private func validateAndSubmit() {
        let validName = FormValidation.name(name)
        nameError = validName == nil ? FormValidation.emptyMessage : nil
        guard let validName else { return }
        onSubmit(SaveAsPresetSubmitResult(name: validName))
    }

    var body: some View {
        ParkSheet(title: "Save as my workout", confirmTitle: "Save", onConfirm: validateAndSubmit) {
            ParkField(
                "Name",
                text: $name,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                }
            )
        }
    }
}

#Preview("SaveAsPresetSheet light") {
    SaveAsPresetSheet().preferredColorScheme(.light)
}

#Preview("SaveAsPresetSheet dark") {
    SaveAsPresetSheet().preferredColorScheme(.dark)
}
