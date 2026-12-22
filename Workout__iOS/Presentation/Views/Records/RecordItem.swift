//
//  RecordItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 14.12.2025.
//

import SwiftUI

/// One row of the Records list: inverse trophy tile, exercise, date, result.
/// The list draws the surface and the separator.
struct RecordItem: View {
    var record: RecordModel

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            RoundedRectangle(cornerRadius: 44 * 12 / 56, style: .continuous)
                .fill(ParkTheme.inverse)
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ParkTheme.inverseAccent)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.exercise)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)

                Text(formatDateToDay(record.date))
                    .font(ParkTheme.label(.caption))
                    .foregroundStyle(ParkTheme.secondaryText)

                if record.isAutomatic {
                    Text("Auto")
                        .font(ParkTheme.label(.caption2))
                        .foregroundStyle(ParkTheme.secondaryText)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: ParkTheme.grid)

            VStack(alignment: .trailing, spacing: 0) {
                Text("\(record.count)")
                    .font(ParkTheme.display(24, relativeTo: .title2))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(getRecordUnitName(unit: record.unit))
                    .font(ParkTheme.label(.caption))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
        }
        .padding(.vertical, ParkTheme.grid)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    List {
        RecordItem(
            record: RecordModel(exercise: "Pull ups", count: 10, unit: .reps, date: Date())
        )
        .listRowBackground(ParkTheme.surface)
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
