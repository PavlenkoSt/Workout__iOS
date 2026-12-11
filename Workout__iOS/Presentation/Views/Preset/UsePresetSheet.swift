//
//  UsePresetSheet.swift
//  Workout__iOS
//

import SwiftUI

struct UsePresetSheet: View {
    @State private var date: Date = Date()

    var preset: Preset
    var createTrainingDayFromPreset: (Date, Preset) -> Void = { _, _ in }

    var body: some View {
        ParkSheet(
            title: "New training day",
            confirmTitle: "Create",
            onConfirm: { createTrainingDayFromPreset(date, preset) }
        ) {
            DatePicker(
                "Training day",
                selection: $date,
                displayedComponents: [.date]
            )
            .datePickerStyle(.graphical)
            .tint(ParkTheme.text)
        }
    }
}

#Preview("UsePresetSheet light") {
    UsePresetSheet(preset: Preset(name: "Preset")).preferredColorScheme(.light)
}

#Preview("UsePresetSheet dark") {
    UsePresetSheet(preset: Preset(name: "Preset")).preferredColorScheme(.dark)
}
