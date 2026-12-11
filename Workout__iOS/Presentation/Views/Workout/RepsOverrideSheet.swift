//
//  RepsOverrideSheet.swift
//  Workout__iOS
//

import SwiftUI

/// Lets the athlete change the value of the next set before logging it.
struct RepsOverrideSheet: View {
    let unit: String
    let onUse: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: Int

    init(initialValue: Int, unit: String, onUse: @escaping (Int) -> Void) {
        self.unit = unit
        self.onUse = onUse
        _value = State(initialValue: min(max(initialValue, 1), 999))
    }

    var body: some View {
        VStack(spacing: WorkoutTheme.grid * 3) {
            HStack(alignment: .firstTextBaseline, spacing: WorkoutTheme.grid) {
                Text("\(value)")
                    .font(WorkoutTheme.display(96))
                    .foregroundStyle(WorkoutTheme.ink)
                    .contentTransition(.numericText(value: Double(value)))
                Text(unit)
                    .font(WorkoutTheme.label)
                    .foregroundStyle(WorkoutTheme.muted)
            }
            .accessibilityElement(children: .combine)

            Stepper(value: $value, in: 1...999) {
                Text(unit.capitalized)
                    .font(WorkoutTheme.label)
            }
            .accessibilityValue("\(value) \(unit)")

            Button {
                onUse(value)
                dismiss()
            } label: {
                Text("Use \(value)")
                    .font(WorkoutTheme.button)
                    .foregroundStyle(WorkoutTheme.background)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(WorkoutTheme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(WorkoutTheme.margin + WorkoutTheme.grid)
        .presentationDetents([.medium])
        .presentationBackground(WorkoutTheme.background)
        .environment(\.colorScheme, .dark)
    }
}

#Preview {
    Color.black
        .sheet(isPresented: .constant(true)) {
            RepsOverrideSheet(initialValue: 4, unit: "reps") { _ in }
        }
}
