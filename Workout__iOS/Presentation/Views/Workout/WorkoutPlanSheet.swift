//
//  WorkoutPlanSheet.swift
//  Workout__iOS
//

import SwiftData
import SwiftUI

/// The full plan of the day. Tap a card to jump to it.
struct WorkoutPlanSheet: View {
    let cards: [WorkoutCard]
    let stations: [PersistentIdentifier: StationColor]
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
                    .listRowBackground(ParkTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ParkTheme.rubber)
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(ParkTheme.rubber)
        .environment(\.colorScheme, .dark)
    }

    private func row(index: Int, card: WorkoutCard) -> some View {
        let isCurrent = card.id == currentID
        let station = stations[card.id] ?? .steel
        let type = card.exercises.first?.type ?? .dynamic
        return HStack(spacing: ParkTheme.grid * 1.5) {
            StationChip(station: station, pictogram: Pictogram.forExercise(name: card.title, type: type), size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.chalk)
                    .lineLimit(1)
                if !card.summary.isEmpty {
                    Text(card.summary)
                        .font(ParkTheme.label(.subheadline))
                        .foregroundStyle(ParkTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: ParkTheme.grid)
            if card.isComplete {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(ParkTheme.chalk)
            } else if isCurrent {
                Circle()
                    .fill(station.fill)
                    .frame(width: 10, height: 10)
            }
        }
        .frame(minHeight: ParkTheme.minTap)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(index + 1). \(card.title)")
        .accessibilityValue(card.isComplete ? "Done" : (isCurrent ? "Current" : ""))
    }
}
