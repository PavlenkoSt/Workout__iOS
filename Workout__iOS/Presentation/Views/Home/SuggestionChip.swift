//
//  SuggestionChip.swift
//  Workout__iOS
//

import SwiftUI

/// A lime capsule under a plan row: "↑ Try 1→6". A tap applies the suggestion; the context menu
/// "Dismiss" hides it. Its own tap target (44 pt tall), so a tap never opens the edit sheet.
struct SuggestionChip: View {
    let suggestion: ProgressSuggestion
    var onApply: () -> Void = {}
    var onDismiss: () -> Void = {}

    var body: some View {
        Button(action: onApply) {
            HStack(spacing: ParkTheme.grid / 2) {
                Image(systemName: "arrow.up")
                    .font(.caption.weight(.bold))
                Text(suggestion.chipText)
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .multilineTextAlignment(.leading)
            }
            // Text on lime is always ink, in light and dark.
            .foregroundStyle(ParkTheme.ink)
            .padding(.horizontal, ParkTheme.grid * 1.5)
            .padding(.vertical, ParkTheme.grid / 2)
            .background(ParkTheme.lime, in: Capsule())
            .frame(minHeight: ParkTheme.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .contextMenu {
            Button(action: onDismiss) {
                Label("Dismiss", systemImage: "xmark")
            }
        }
        .accessibilityLabel("Suggestion: try \(suggestion.accessibilityValue), double-tap to apply")
        .accessibilityAction(named: "Dismiss", onDismiss)
    }
}

#if DEBUG
#Preview("Suggestion chips") {
    VStack(alignment: .leading, spacing: 0) {
        SuggestionChip(suggestion: .ladder(from: 1, to: 6, step: 1))
        SuggestionChip(suggestion: .reps(11))
        SuggestionChip(suggestion: .hold(seconds: 35))
            .environment(\.colorScheme, .dark)
    }
    .padding()
    .background(ParkTheme.surface)
}
#endif
