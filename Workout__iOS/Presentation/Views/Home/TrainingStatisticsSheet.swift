//
//  TrainingStatisticsSheet.swift
//  Workout__iOS
//

import SwiftUI
import SwiftData

struct TrainingStatisticsSheet: View {
    let exercises: [TrainingExercise]

    private var entries: [(card: WorkoutCard, row: StatisticsRow, station: StationColor)] {
        let (cards, colors) = Stations.cardsWithColors(for: exercises)
        return TrainingStatistics.rows(for: cards).map { entry in
            (entry.card, entry.row, colors[entry.card.id] ?? .lime)
        }
    }

    var body: some View {
        let entries = self.entries
        let rows = entries.map(\.row)
        let hasReps = rows.contains { $0.unit == "reps" }
        let totals = TrainingStatistics.totals(for: rows)

        ParkSheet(title: "Training statistics") {
            if entries.isEmpty {
                Text("No statistics available")
                    .font(ParkTheme.label(.body))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .padding(.vertical, ParkTheme.margin)
                    .frame(maxWidth: .infinity)
            } else {
                if hasReps {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(totals.done) / \(totals.planned)")
                            .font(ParkTheme.display(34, relativeTo: .title))
                            .foregroundStyle(ParkTheme.text)
                        Text("reps")
                            .font(ParkTheme.label(.caption, weight: .semibold))
                            .foregroundStyle(ParkTheme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }

                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                        if index > 0 {
                            Rectangle().fill(ParkTheme.rule).frame(height: 1)
                                .padding(.leading, 36 + 12)
                        }
                        statisticsRow(entry.row, card: entry.card, station: entry.station)
                    }
                }
                .padding(.horizontal, 12)
                .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private func statisticsRow(_ row: StatisticsRow, card: WorkoutCard, station: StationColor) -> some View {
        HStack(spacing: 12) {
            StationChip(station: station, icon: ExerciseIcon(card: card), size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                Text("\(row.done) of \(row.planned) \(row.unit)")
                    .font(ParkTheme.label(.caption))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if row.done >= row.planned {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(ParkTheme.text)
                    .accessibilityLabel("Done")
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: ParkTheme.minTap)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Training statistics light") {
    TrainingStatisticsPreview().preferredColorScheme(.light)
}

#Preview("Training statistics dark") {
    TrainingStatisticsPreview().preferredColorScheme(.dark)
}

private struct TrainingStatisticsPreview: View {
    @State private var container = WorkoutPreviewData.container()

    var body: some View {
        let day = WorkoutPreviewData.day(in: container.mainContext, ladderDone: 2, dipsDone: 3, plankDone: 1)
        TrainingStatisticsSheet(exercises: day.exercises)
    }
}
