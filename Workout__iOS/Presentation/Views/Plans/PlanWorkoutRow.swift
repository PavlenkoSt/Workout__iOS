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
                Text(workout.name)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)

                // The names give way first, so the minutes always show.
                HStack(spacing: 0) {
                    Text(PlansSections.workoutNames(workout))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    Text(" · \(PlansSections.minutesText(workout))")
                        .lineLimit(1)
                        .fixedSize()
                }
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PlansSections.workoutLine(workout))
            }
            .layoutPriority(1)

            Spacer(minLength: 0)

            if isLocked {
                ProChip()
                    .fixedSize()
            }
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
