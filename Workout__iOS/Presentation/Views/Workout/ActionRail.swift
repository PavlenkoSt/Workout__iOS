//
//  ActionRail.swift
//  Workout__iOS
//

import SwiftUI

/// Right-edge rail of round glyph buttons with small labels.
struct ActionRail: View {
    let canUndo: Bool
    let canOverride: Bool
    let canSkip: Bool
    let overrideUnit: String
    let onUndo: () -> Void
    let onReps: () -> Void
    let onSkip: () -> Void
    let onPlan: () -> Void

    var body: some View {
        VStack(spacing: WorkoutTheme.grid) {
            RailButton(symbol: "arrow.uturn.backward", label: "Undo",
                       accessibility: "Undo last set", isEnabled: canUndo, action: onUndo)
            RailButton(symbol: "plusminus", label: "Reps",
                       accessibility: "Change \(overrideUnit) for this set", isEnabled: canOverride, action: onReps)
            RailButton(symbol: "forward.end", label: "Skip",
                       accessibility: "Skip to next exercise", isEnabled: canSkip, action: onSkip)
            RailButton(symbol: "list.bullet", label: "Plan",
                       accessibility: "Show workout plan", isEnabled: true, action: onPlan)
        }
    }
}

private struct RailButton: View {
    let symbol: String
    let label: String
    let accessibility: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(WorkoutTheme.ink)
                    .frame(width: 56, height: 56)
                    .background(WorkoutTheme.control, in: Circle())
                Text(label)
                    .font(WorkoutTheme.railLabel)
                    .foregroundStyle(WorkoutTheme.ink)
                    .lineLimit(1)
            }
            .frame(minWidth: WorkoutTheme.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    ActionRail(canUndo: true, canOverride: true, canSkip: false, overrideUnit: "reps",
               onUndo: {}, onReps: {}, onSkip: {}, onPlan: {})
        .padding()
        .background(WorkoutTheme.background)
}
