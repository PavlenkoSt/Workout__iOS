import SwiftUI

/// Rounded-square powder-coat chip: station colour with the exercise-type icon in `onFill`. Decorative.
struct StationChip: View {
    let station: StationColor
    let icon: ExerciseIcon
    let size: CGFloat

    init(station: StationColor, icon: ExerciseIcon, size: CGFloat = 44) {
        self.station = station
        self.icon = icon
        self.size = size
    }

    var body: some View {
        // 12 pt corner on a 56 pt chip; the icon fills half the chip.
        RoundedRectangle(cornerRadius: size * 12 / 56, style: .continuous)
            .fill(station.fill)
            .frame(width: size, height: size)
            .overlay {
                ExerciseIconView(icon, size: size * 0.5, color: station.onFill)
            }
            .accessibilityHidden(true)
    }
}

#Preview("Station chips") {
    HStack(spacing: 12) {
        StationChip(station: .lime, icon: .reps, size: 56)
        StationChip(station: .orange, icon: .ladder, size: 56)
        StationChip(station: .green, icon: .hold, size: 56)
        StationChip(station: .steel, icon: .warmup, size: 56)
        StationChip(station: .lime, icon: .flexibility)
        StationChip(station: .orange, icon: .handBalance, size: 32)
    }
    .padding(ParkTheme.margin)
    .background(ParkTheme.surface)
}
