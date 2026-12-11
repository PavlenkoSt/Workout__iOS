//
//  RepsOverrideSheet.swift
//  Workout__iOS
//

import SwiftUI

/// Lets the athlete change the value of the next set before logging it.
struct RepsOverrideSheet: View {
    let unit: String
    let station: StationColor
    let onUse: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: Int

    init(initialValue: Int, unit: String, station: StationColor, onUse: @escaping (Int) -> Void) {
        self.unit = unit
        self.station = station
        self.onUse = onUse
        _value = State(initialValue: min(max(initialValue, 1), 999))
    }

    var body: some View {
        VStack(spacing: ParkTheme.grid * 3) {
            HStack(alignment: .firstTextBaseline, spacing: ParkTheme.grid) {
                Text("\(value)")
                    .font(ParkTheme.display(96))
                    .foregroundStyle(ParkTheme.chalk)
                    .contentTransition(.numericText(value: Double(value)))
                Text(unit)
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)

            Stepper(value: $value, in: 1...999) {
                Text(unit.capitalized)
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .foregroundStyle(ParkTheme.chalk)
            }
            .accessibilityValue("\(value) \(unit)")

            Button {
                onUse(value)
                dismiss()
            } label: {
                Text("Use \(value)")
                    .font(ParkTheme.label(.title3, weight: .bold))
                    .foregroundStyle(station.onFill)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(station.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(ParkTheme.margin + ParkTheme.grid)
        .presentationDetents([.medium])
        .presentationBackground(ParkTheme.rubber)
        .environment(\.colorScheme, .dark)
    }
}

#Preview {
    Color.black
        .sheet(isPresented: .constant(true)) {
            RepsOverrideSheet(initialValue: 4, unit: "reps", station: .lime) { _ in }
        }
}
