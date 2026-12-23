import SwiftUI

/// One ready workout in the Plans list: station chip with the type icon, the name,
/// "<short exercise names> · <minutes> min" and a Pro chip when the workout is locked.
/// The list draws the surface, the separator and the chevron.
struct PlanWorkoutRow: View {
    let workout: PlanWorkout
    let station: StationColor
    let isLocked: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: ParkTheme.grid * 1.5) {
            StationChip(station: station, icon: PlansSections.icon(for: workout), size: 44)

            VStack(alignment: .leading, spacing: 2) {
                // The Pro chip sits on the name line, so the exercise line has the full width.
                HStack(alignment: .center, spacing: ParkTheme.grid) {
                    Text(workout.name)
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    Spacer(minLength: 0)
                    if isLocked {
                        ProChip(isCompact: true)
                            .fixedSize()
                    }
                }

                Text(PlansSections.workoutLine(workout))
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
        }
        .padding(.vertical, ParkTheme.grid)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    List {
        ForEach(Array(ProgramCatalog.workouts.enumerated()), id: \.element.id) { index, workout in
            PlanWorkoutRow(
                workout: workout,
                station: [StationColor.orange, .green, .lime][index % 3],
                isLocked: !workout.isFree
            )
            .listRowBackground(ParkTheme.surface)
        }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
