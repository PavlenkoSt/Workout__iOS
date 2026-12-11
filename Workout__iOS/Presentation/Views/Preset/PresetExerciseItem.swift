//
//  PresetExerciseItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 17.12.2025.
//

import SwiftUI

/// One row of a preset: station chip, name, structure line ("3 × 10 · rest 90 s").
struct PresetExerciseItem: View {
    var presetExercise: PresetExercise
    /// Station colour of the row. The screen passes it so the colours cycle like on Home.
    var station: StationColor

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// "3 × 10 · rest 90 s" (reps), "3 × 45 s" (hold), "{n} reps" (ladder rung), "Session".
    static func structureLine(for exercise: PresetExercise) -> String {
        if exercise.ladderGroupID != nil {
            return "\(exercise.reps) reps"
        }
        switch exercise.type {
        case .warmup, .flexibilitySession, .handBalanceSession:
            return "Session"
        case .staticType:
            return "\(exercise.sets) × \(exercise.reps) s"
        case .dynamic, .ladder:
            let shape = "\(exercise.sets) × \(exercise.reps)"
            return exercise.rest > 0 ? "\(shape) · rest \(exercise.rest) s" : shape
        }
    }

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            StationChip(
                station: station,
                icon: ExerciseIcon(type: presetExercise.type),
                size: 44
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(getPresetExerciseName(exercise: presetExercise))
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .truncationMode(.tail)
                Text(Self.structureLine(for: presetExercise))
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
            presetExercise: PresetExercise(
                name: "Pull ups",
                order: 0,
                sets: 3,
                reps: 10,
                rest: 90,
                preset: preset,
                type: .dynamic
            ),
            station: .lime
        )
        .listRowBackground(ParkTheme.surface)
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
