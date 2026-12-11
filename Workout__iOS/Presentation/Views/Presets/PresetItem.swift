//
//  PresetItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 15.12.2025.
//

import SwiftUI

/// One row of the Presets list: inverse tile with a stack icon, name, exercise count.
/// The list draws the surface, the separator and the chevron.
struct PresetItem: View {
    var preset: Preset

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            RoundedRectangle(cornerRadius: 44 * 12 / 56, style: .continuous)
                .fill(ParkTheme.inverse)
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ParkTheme.inverseAccent)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(preset.name)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)

                Text(PresetRow.exerciseCountText(for: preset.exercises))
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
            .layoutPriority(1)

            Spacer(minLength: 0)
        }
        .padding(.vertical, ParkTheme.grid)
        .contentShape(Rectangle())
    }
}

#Preview {
    List {
        PresetItem(preset: Preset(name: "Hardcore training"))
            .listRowBackground(ParkTheme.surface)
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
