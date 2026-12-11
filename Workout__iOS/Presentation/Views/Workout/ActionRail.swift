//
//  ActionRail.swift
//  Workout__iOS
//

import SwiftUI

/// Right-edge rail of round glyph buttons with small labels, tinted for the station field.
struct ActionRail: View {
    let tint: Color
    let canUndo: Bool
    let canOverride: Bool
    let canSkip: Bool
    let overrideUnit: String
    let onUndo: () -> Void
    let onReps: () -> Void
    let onSkip: () -> Void
    let onPlan: () -> Void

    @Environment(\.workoutCompact) private var isCompact

    var body: some View {
        VStack(spacing: isCompact ? 6 : ParkTheme.grid) {
            RailButton(symbol: "arrow.uturn.backward", label: "Undo", tint: tint,
                       accessibility: "Undo last set", isEnabled: canUndo, action: onUndo)
            RailButton(symbol: "plusminus", label: "Reps", tint: tint,
                       accessibility: "Change \(overrideUnit) for this set", isEnabled: canOverride, action: onReps)
            RailButton(symbol: "forward.end", label: "Skip", tint: tint,
                       accessibility: "Skip to next exercise", isEnabled: canSkip, action: onSkip)
            RailButton(symbol: "list.bullet", label: "Plan", tint: tint,
                       accessibility: "Show workout plan", isEnabled: true, action: onPlan)
        }
    }
}

private struct RailButton: View {
    let symbol: String
    let label: String
    let tint: Color
    let accessibility: String
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.workoutCompact) private var isCompact

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: isCompact ? 17 : 19, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: isCompact ? 44 : 48, height: isCompact ? 44 : 48)
                    .background(tint.opacity(0.1), in: Circle())
                // Compact: icon only; VoiceOver still reads the full label.
                if !isCompact {
                    Text(label)
                    .font(ParkTheme.label(.caption2, weight: .bold))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .fixedSize()
                    // The rail must fit beside the hero in the station field.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            }
            .frame(minWidth: ParkTheme.minTap)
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
    ActionRail(tint: StationColor.lime.onFill, canUndo: true, canOverride: true, canSkip: false,
               overrideUnit: "reps", onUndo: {}, onReps: {}, onSkip: {}, onPlan: {})
        .padding()
        .background(StationColor.lime.fill)
}
