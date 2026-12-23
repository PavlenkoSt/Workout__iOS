//
//  ExercisesList.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 30.11.2025.
//

import SwiftData
import SwiftUI

/// The day plan as one grouped surface: one row per card (a ladder is one row).
/// Tap a row to edit; swipe right for "+1 set" / "Undo set"; swipe left to delete; drag to reorder.
/// `header` scrolls with the plan (day title, Start workout). The last row of the plan is
/// "Add exercise". On a wide screen the content is a centred column of `ParkTheme.columnWidth`.
struct ExercisesList<Header: View>: View {
    var exercises: [TrainingExercise]

    var onDeleteExercise: (TrainingExercise) -> Void = { _ in }
    /// Deletes all rungs of a ladder.
    var onDeleteExercises: ([TrainingExercise]) -> Void = { _ in }
    var onUpdateExercise: (TrainingExercise) -> Void = { _ in }
    /// Card indices, as `List.onMove` gives them.
    var onMoveCards: (IndexSet, Int) -> Void = { _, _ in }
    var onIncrementSet: (TrainingExercise) -> Void = { _ in }
    var onDecrementSet: (TrainingExercise) -> Void = { _ in }
    /// The "Add exercise" row at the end of the plan.
    var onAddExercise: () -> Void = {}
    /// Progress suggestions to show, keyed by `WorkoutCard.id`.
    var suggestions: [PersistentIdentifier: ProgressSuggestion] = [:]
    var onApplySuggestion: (ProgressSuggestion, WorkoutCard) -> Void = { _, _ in }
    var onDismissSuggestion: (WorkoutCard) -> Void = { _ in }
    @ViewBuilder var header: () -> Header

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var ladderToDelete: WorkoutCard?
    @State private var listWidth: CGFloat = 0

    /// Side margin that keeps the content in a centred column on a wide screen.
    /// Nil on a narrower screen (a phone), so the system list margins stay unchanged there.
    private var columnInset: CGFloat? {
        let inset = (listWidth - ParkTheme.columnWidth) / 2
        return inset > ParkTheme.margin ? inset : nil
    }

    var body: some View {
        let (cards, stations) = Stations.cardsWithColors(for: exercises)

        List {
            Section {
                ForEach(cards) { card in
                    row(card: card, station: stations[card.id] ?? .steel)
                }
                .onMove(perform: onMoveCards)
                addExerciseRow
            } header: {
                // A section header, not a row: inset-grouped rows are clipped to the section's
                // rounded corners, which cut the first letter of the day headline.
                header()
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
                    .padding(.bottom, ParkTheme.margin)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.horizontal, columnInset, for: .scrollContent)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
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
        VStack(alignment: .leading, spacing: 0) {
            editButton(card: card, station: station)
            if let suggestion = suggestions[card.id] {
                // A sibling of the edit button, not inside it, so a tap applies and never edits.
                SuggestionChip(
                    suggestion: suggestion,
                    onApply: { animate { onApplySuggestion(suggestion, card) } },
                    onDismiss: { animate { onDismissSuggestion(card) } }
                )
                // Under the structure line; at accessibility sizes, under the progress.
                .padding(.leading, dynamicTypeSize.isAccessibilitySize
                         ? 0 : ParkTheme.minTap + ParkTheme.grid * 1.5)
                // The row's bottom padding already spaces it from the structure line.
                .padding(.top, -ParkTheme.grid)
                .transition(.opacity)
            }
        }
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
                Label("+1 set", systemImage: "plus")
            }
            // Fixed ink in both appearances: the system draws the label white, which is
            // unreadable on chalk.
            .tint(ParkTheme.ink)

            Button {
                decrement(card)
            } label: {
                Label("Undo set", systemImage: "arrow.uturn.backward")
            }
            .tint(ParkTheme.steelDark)
        }
    }

    private func editButton(card: WorkoutCard, station: StationColor) -> some View {
        Button {
            edit(card)
        } label: {
            ExerciseItem(card: card, station: station)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(HomeSummary.displayTitle(for: card)), \(HomeSummary.structureLine(for: card))")
        .accessibilityValue(HomeSummary.statusText(for: card))
        .accessibilityHint("Edit")
        .accessibilityAction(named: "+1 set") { increment(card) }
        .accessibilityAction(named: "Undo set") { decrement(card) }
        .accessibilityAction(named: "Delete") { delete(card) }
    }

    /// Last row of the plan: a steel-outline chip with a plus, and "Add exercise".
    private var addExerciseRow: some View {
        Button(action: onAddExercise) {
            HStack(spacing: ParkTheme.grid * 1.5) {
                RoundedRectangle(cornerRadius: 44 * 12 / 56, style: .continuous)
                    .strokeBorder(ParkTheme.steel, lineWidth: 1.5)
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(ParkTheme.text)
                    }
                    .accessibilityHidden(true)
                Text("Add exercise")
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                Spacer(minLength: 0)
            }
            .padding(.vertical, ParkTheme.grid)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(ParkTheme.surface)
        .listRowSeparatorTint(ParkTheme.rule)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .moveDisabled(true)
        .accessibilityLabel("Add exercise")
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

#if DEBUG
#Preview("Plan, light") {
    let container = WorkoutPreviewData.container()
    let day = HomePreviewData.day(in: container.mainContext)
    ExercisesList(exercises: day.exercises) { EmptyView() }
        .background(ParkTheme.ground)
}

#Preview("Plan, dark, 10 long names") {
    let container = WorkoutPreviewData.container()
    let day = HomePreviewData.longDay(in: container.mainContext)
    ExercisesList(exercises: day.exercises) { EmptyView() }
        .background(ParkTheme.ground)
        .environment(\.colorScheme, .dark)
}
#endif
