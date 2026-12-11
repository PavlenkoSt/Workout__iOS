//
//  ExerciseItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 30.11.2025.
//

import SwiftData
import SwiftUI

/// One row of the day plan: station chip, name + structure, chalk tally + status.
/// A ladder is one row for all its rungs.
struct ExerciseItem: View {
    let card: WorkoutCard
    let station: StationColor

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var pictogram: Pictogram {
        Pictogram.forExercise(name: card.title, type: card.exercises.first?.type ?? .dynamic)
    }

    private var doneSteps: Int { card.steps.filter(\.isDone).count }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Large text: the progress moves under the name, so nothing is clipped.
                VStack(alignment: .leading, spacing: ParkTheme.grid) {
                    HStack(alignment: .top, spacing: ParkTheme.grid * 1.5) {
                        chip
                        titles
                    }
                    progress(alignment: .leading)
                }
            } else {
                HStack(spacing: ParkTheme.grid * 1.5) {
                    chip
                    titles
                    Spacer(minLength: ParkTheme.grid)
                    progress(alignment: .trailing)
                }
            }
        }
        .padding(.vertical, ParkTheme.grid)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var chip: some View {
        StationChip(station: station, pictogram: pictogram, size: 44)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(HomeSummary.displayTitle(for: card))
                .font(ParkTheme.label(.body, weight: .semibold))
                .foregroundStyle(ParkTheme.text)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .truncationMode(.tail)
            Text(HomeSummary.structureLine(for: card))
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
        }
        .layoutPriority(1)
    }

    private func progress(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            if card.kind == .session && card.isComplete {
                Image(systemName: "checkmark")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(ParkTheme.text)
                    .frame(height: 22)
            } else {
                ChalkTally(done: doneSteps, total: card.steps.count, color: ParkTheme.text)
            }
            Text(HomeSummary.statusText(for: card))
                .font(ParkTheme.label(.caption, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)
                .lineLimit(1)
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Rows, light and dark") {
    let container = WorkoutPreviewData.container()
    let day = HomePreviewData.day(in: container.mainContext)
    let cards = WorkoutCard.makeCards(from: day.exercises)
    let stations = Stations.colors(for: cards)
    VStack(spacing: 0) {
        ForEach(["light", "dark"], id: \.self) { mode in
            VStack(spacing: 0) {
                ForEach(cards) { card in
                    ExerciseItem(card: card, station: stations[card.id] ?? .steel)
                        .padding(.horizontal)
                    Divider()
                }
            }
            .background(ParkTheme.surface)
            .environment(\.colorScheme, mode == "dark" ? .dark : .light)
        }
    }
}
#endif
