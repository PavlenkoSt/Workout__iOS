//
//  ExercisesList.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 30.11.2025.
//

import SwiftData
import SwiftUI
import UIKit

/// The day plan as one grouped surface: one row per card (a ladder is one row).
/// Tap a row to edit; swipe right for "+1 set" / "Undo set"; swipe left to delete; drag to reorder.
/// `header` scrolls with the plan (day title, Start workout).
struct ExercisesList<Header: View, Footer: View>: View {
    var exercises: [TrainingExercise]

    var onDeleteExercise: (TrainingExercise) -> Void = { _ in }
    /// Deletes all rungs of a ladder.
    var onDeleteExercises: ([TrainingExercise]) -> Void = { _ in }
    var onUpdateExercise: (TrainingExercise) -> Void = { _ in }
    /// Card indices, as `List.onMove` gives them.
    var onMoveCards: (IndexSet, Int) -> Void = { _, _ in }
    var onIncrementSet: (TrainingExercise) -> Void = { _ in }
    var onDecrementSet: (TrainingExercise) -> Void = { _ in }
    /// Shown under the plan, trailing (the add button). It scrolls with the plan, so it never
    /// covers the last row.
    @ViewBuilder var footer: () -> Footer
    @ViewBuilder var header: () -> Header

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var ladderToDelete: WorkoutCard?

    var body: some View {
        let cards = WorkoutCard.makeCards(from: exercises)
        let stations = Stations.colors(for: cards)

        List {
            Section {
                header()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
            }

            Section {
                ForEach(cards) { card in
                    row(card: card, station: stations[card.id] ?? .steel)
                }
                .onMove(perform: onMoveCards)
            } footer: {
                HStack {
                    Spacer()
                    footer()
                }
                // Pull the button up into the footer's default top gap.
                .padding(.top, -ParkTheme.grid)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(ParkTheme.margin)
        .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
        // Clearance above the tab bar when the plan is scrolled to its end.
        .contentMargins(.bottom, ParkTheme.margin * 2, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .alert(
            "Delete ladder?",
            isPresented: Binding(
                get: { ladderToDelete != nil },
                set: { if !$0 { ladderToDelete = nil } }
            ),
            presenting: ladderToDelete
        ) { card in
            Button("Delete", role: .destructive) {
                onDeleteExercises(card.exercises)
            }
            Button("Cancel", role: .cancel) {}
        } message: { card in
            Text("This removes all \(card.exercises.count) rungs.")
        }
    }

    private func row(card: WorkoutCard, station: StationColor) -> some View {
        Button {
            edit(card)
        } label: {
            ExerciseItem(card: card, station: station)
        }
        .buttonStyle(.plain)
        .listRowBackground(ParkTheme.surface)
        .listRowSeparatorTint(ParkTheme.rule)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // A ladder asks first, so its button is not `.destructive` (that role can
            // animate the row out before the alert answers).
            Button(role: card.isLadder ? nil : .destructive) {
                delete(card)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                increment(card)
            } label: {
                SwipeActionLabel.addSet
            }
            .tint(ParkTheme.lime)
            .accessibilityLabel("+1 set")

            Button {
                decrement(card)
            } label: {
                Label("Undo set", systemImage: "arrow.uturn.backward")
            }
            .tint(ParkTheme.steelDark)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(card.title), \(HomeSummary.structureLine(for: card))")
        .accessibilityValue(HomeSummary.statusText(for: card))
        .accessibilityHint("Edit")
        .accessibilityAction(named: "+1 set") { increment(card) }
        .accessibilityAction(named: "Undo set") { decrement(card) }
        .accessibilityAction(named: "Delete") { delete(card) }
    }

    private func edit(_ card: WorkoutCard) {
        guard let exercise = HomeSummary.exerciseToEdit(in: card) else { return }
        onUpdateExercise(exercise)
    }

    private func delete(_ card: WorkoutCard) {
        if card.isLadder {
            ladderToDelete = card
        } else if let exercise = card.exercises.first {
            onDeleteExercise(exercise)
        }
    }

    private func increment(_ card: WorkoutCard) {
        guard let exercise = HomeSummary.exerciseToLog(in: card) else { return }
        animate { onIncrementSet(exercise) }
    }

    private func decrement(_ card: WorkoutCard) {
        guard let exercise = HomeSummary.exerciseToUndo(in: card) else { return }
        animate { onDecrementSet(exercise) }
    }

    /// Row text and layout changes animate; under Reduce Motion they change at once.
    private func animate(_ change: () -> Void) {
        if reduceMotion {
            change()
        } else {
            withAnimation(.default, change)
        }
    }
}

/// Swipe action buttons draw their label in white. "+1 set" sits on lime, where white text
/// fails contrast, so its label is a pre-rendered ink image.
@MainActor
private enum SwipeActionLabel {
    static let addSet: Image = {
        let content = VStack(spacing: 4) {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .bold))
            Text("+1 set")
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(ParkTheme.ink)
        .padding(2)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        guard let image = renderer.uiImage?.withRenderingMode(.alwaysOriginal) else {
            return Image(systemName: "plus")
        }
        return Image(uiImage: image)
    }()
}

#if DEBUG
#Preview("Plan, light") {
    let container = WorkoutPreviewData.container()
    let day = HomePreviewData.day(in: container.mainContext)
    ExercisesList(exercises: day.exercises, footer: { EmptyView() }) { EmptyView() }
        .background(ParkTheme.ground)
}

#Preview("Plan, dark, 10 long names") {
    let container = WorkoutPreviewData.container()
    let day = HomePreviewData.longDay(in: container.mainContext)
    ExercisesList(exercises: day.exercises, footer: { EmptyView() }) { EmptyView() }
        .background(ParkTheme.ground)
        .environment(\.colorScheme, .dark)
}
#endif
