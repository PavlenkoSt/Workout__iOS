//
//  WorkoutPlanSheet.swift
//  Workout__iOS
//

import SwiftData
import SwiftUI

/// The full plan of the day. Tap a card to jump to it.
struct WorkoutPlanSheet: View {
    let cards: [WorkoutCard]
    let currentID: PersistentIdentifier?
    let onSelect: (PersistentIdentifier) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    Button {
                        onSelect(card.id)
                        dismiss()
                    } label: {
                        row(index: index, card: card)
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .environment(\.colorScheme, .dark)
    }

    private func row(index: Int, card: WorkoutCard) -> some View {
        let isCurrent = card.id == currentID
        return HStack(spacing: WorkoutTheme.grid * 1.5) {
            Text("\(index + 1)")
                .font(WorkoutTheme.display(22))
                .foregroundStyle(WorkoutTheme.muted)
                .frame(width: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title)
                    .font(.body.weight(.semibold))
                if !card.summary.isEmpty {
                    Text(card.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: WorkoutTheme.grid)
            if card.isComplete {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
            } else if isCurrent {
                Circle()
                    .fill(WorkoutTheme.accent)
                    .frame(width: 10, height: 10)
            }
        }
        .frame(minHeight: WorkoutTheme.minTap)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(card.isComplete ? "Done" : (isCurrent ? "Current" : ""))
    }
}
