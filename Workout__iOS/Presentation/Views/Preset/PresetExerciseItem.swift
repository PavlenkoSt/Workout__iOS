//
//  PresetExerciseItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 17.12.2025.
//

import SwiftUI

/// One row of a preset: station chip, name, structure line ("3 × 10 · rest 90 s",
/// "Ladder 1 → 5"). A ladder saved in the preset is one row with the ladder icon.
struct PresetExerciseItem: View {
    var row: PresetRow
    /// Station colour of the row. The screen passes it so the colours cycle like on Home.
    var station: StationColor

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            StationChip(
                station: station,
                icon: row.icon,
                size: 44
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(getPresetExerciseName(exercise: row.first))
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .truncationMode(.tail)
                Text(row.structureLine)
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
            }
            .layoutPriority(1)

            Spacer(minLength: 0)
        }
        .padding(.vertical, ParkTheme.grid)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview {
    let preset = Preset(name: "Some preset")
    List {
        PresetExerciseItem(
            row: PresetRow(exercises: [
                PresetExercise(
                    name: "Pull ups",
                    order: 0,
                    sets: 3,
                    reps: 10,
                    rest: 90,
                    preset: preset,
                    type: .dynamic
                )
            ]),
            station: .lime
        )
        .listRowBackground(ParkTheme.surface)
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
