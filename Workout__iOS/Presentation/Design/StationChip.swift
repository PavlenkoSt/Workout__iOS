import SwiftUI

/// Rounded-square powder-coat chip: station colour with the pictogram in `onFill`. Decorative.
struct StationChip: View {
    let station: StationColor
    let pictogram: Pictogram
    let size: CGFloat

    init(station: StationColor, pictogram: Pictogram, size: CGFloat = 44) {
        self.station = station
        self.pictogram = pictogram
        self.size = size
    }

    var body: some View {
        // Proportions from the sketch: 56 pt chip, 12 pt corner, 44 pt figure.
        RoundedRectangle(cornerRadius: size * 12 / 56, style: .continuous)
            .fill(station.fill)
            .frame(width: size, height: size)
            .overlay {
                PictogramView(pictogram, size: size * 44 / 56, color: station.onFill)
            }
            .accessibilityHidden(true)
    }
}

#Preview("Station chips") {
    VStack(spacing: 16) {
        HStack(spacing: 12) {
            StationChip(station: .steel, pictogram: .warmup, size: 56)
            StationChip(station: .lime, pictogram: .pullUp, size: 56)
            StationChip(station: .orange, pictogram: .dip, size: 56)
            StationChip(station: .green, pictogram: .handstand, size: 56)
        }
        HStack(spacing: 12) {
            StationChip(station: .lime, pictogram: .pushUp)
            StationChip(station: .orange, pictogram: .squat)
            StationChip(station: .green, pictogram: .hold)
            StationChip(station: .steel, pictogram: .stretch)
            StationChip(station: .lime, pictogram: .generic, size: 32)
        }
    }
    .padding(ParkTheme.margin)
    .background(ParkTheme.surface)
}
