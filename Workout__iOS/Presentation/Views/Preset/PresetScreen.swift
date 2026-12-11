//
//  Preset.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 17.12.2025.
//

import SwiftUI

enum PresetSheetType: Identifiable {
    case use
    case addExercise

    var id: Int { hashValue }
}

struct PresetScreen: View {
    @State private var activeSheet: PresetSheetType?

    @State private var exerciseSheetHeight: CGFloat = 0
    @State private var useSheetHeight: CGFloat = 0

    @State private var exerciseToEdit: PresetExercise? = nil

    var preset: Preset
    var onUse: (Preset) -> Void = { _ in }
    var addDefaultExerciseToPreset:
        (DefaultExerciseSubmitResult, Preset) -> Void = { _, _ in }
    var addLadderExerciseToPreset:
        (LadderExerciseSubmitResult, Preset) -> Void = { _, _ in }
    var addSimpleExerciseToPreset:
        (SimpleExerciseSubmitResult, Preset) -> Void = { _, _ in }
    var deleteExerciseFromPreset: (PresetExercise) -> Void = { _ in }
    var createTrainingDayFromPreset: (Date, Preset) -> Void = {
        _,
        _ in
    }
    var updatePresetExercisesOrder: ([PresetExercise]) -> Void = { _ in }
    var saveChanges: () -> Void = {}

    var exerciseToEditFields: DefaultExerciseFormResult? {
        if let exerciseToEdit = exerciseToEdit {
            DefaultExerciseFormResult(
                name: exerciseToEdit.name,
                reps: exerciseToEdit.reps,
                sets: exerciseToEdit.sets,
                rest: exerciseToEdit.rest
            )
        } else {
            nil
        }
    }

    /// Rows in order: a saved ladder is one row, like a ladder card on Home.
    var rows: [PresetRow] {
        PresetRow.makeRows(from: preset.exercises)
    }

    private var titleHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(preset.name.uppercased())
                .font(ParkTheme.display(34, relativeTo: .largeTitle))
                .foregroundStyle(ParkTheme.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Text(PresetRow.exerciseCountText(for: preset.exercises))
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowView(_ row: PresetRow, station: StationColor) -> some View {
        PresetExerciseItem(row: row, station: station)
            .listRowBackground(ParkTheme.surface)
            .listRowSeparatorTint(ParkTheme.rule)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                // Delete on a ladder row deletes all its rungs.
                Button(role: .destructive) {
                    for exercise in row.exercises {
                        deleteExerciseFromPreset(exercise)
                    }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                // The edit sheet changes one exercise, not a whole ladder: no Edit on ladder rows.
                if !row.isLadder {
                    Button {
                        exerciseToEdit = row.first
                        activeSheet = .addExercise
                    } label: {
                        Label("Edit", systemImage: "square.and.pencil")
                    }
                    .tint(ParkTheme.steelDark)
                }
            }
    }

    /// Last row: a steel-outline chip with a plus, and "Add exercise" (same as Home).
    private var addExerciseRow: some View {
        Button {
            exerciseToEdit = nil
            activeSheet = .addExercise
        } label: {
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

    /// Moves whole rows: a ladder moves with all its rungs.
    private func handleMove(from source: IndexSet, to destination: Int) {
        updatePresetExercisesOrder(PresetRow.move(rows, fromOffsets: source, toOffset: destination))
    }

    var body: some View {
        let presetRows = rows
        let stations = PresetRow.colors(for: presetRows)

        List {
            Section {
                ForEach(Array(presetRows.enumerated()), id: \.element.id) { index, row in
                    rowView(row, station: stations[index])
                }
                .onMove(perform: handleMove)
                addExerciseRow
            } header: {
                // A section header, not a row: inset-grouped rows are clipped to the
                // section's rounded corners, which cut the first letter of the title.
                titleHeader
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
                    .padding(.bottom, ParkTheme.margin)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
        .contentMargins(.bottom, ParkTheme.margin * 2, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background {
            SpeckleGround(
                base: ParkTheme.ground,
                speck: ParkTheme.speck,
                density: 0.06
            )
            // One flattened layer: the list scrolls over it without redrawing the speckles.
            .drawingGroup()
            .ignoresSafeArea()
        }
        // The Anton headline is the visible title. The navigation title stays for VoiceOver
        // and Back labels; the empty principal item keeps it out of the bar.
        .navigationTitle(preset.name)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityHidden(true)
            }
            if !preset.exercises.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(
                        "Use",
                        action: { activeSheet = .use }
                    )
                    .tint(ParkTheme.text)
                }
            }
        }
        .tint(ParkTheme.text)
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .use:
                    UsePresetSheet(
                        preset: preset,
                        createTrainingDayFromPreset: { date, preset in
                            createTrainingDayFromPreset(date, preset)
                            activeSheet = nil
                        }
                    )
                    .parkSheetDetent($useSheetHeight)
                case .addExercise:
                    ExerciseSheet(
                        onSubmitDefaultExercise: { result in
                            if let exerciseToEdit = exerciseToEdit {
                                exerciseToEdit.name = result.name
                                exerciseToEdit.sets = result.sets
                                exerciseToEdit.reps = result.reps
                                exerciseToEdit.rest = result.rest
                                exerciseToEdit.type = result.exerciseType
                                saveChanges()
                            } else {
                                addDefaultExerciseToPreset(result, preset)
                            }
                            activeSheet = nil
                        },
                        onSubmitLadderExercise: { result in
                            addLadderExerciseToPreset(result, preset)
                            activeSheet = nil
                        },
                        onSubmitSimpleExercise: { result in
                            if let exerciseToEdit = exerciseToEdit {
                                exerciseToEdit.name = "simple_exercise"
                                exerciseToEdit.sets = 1
                                exerciseToEdit.reps = 1
                                exerciseToEdit.rest = 1
                                exerciseToEdit.type = result.exerciseType
                                saveChanges()
                            } else {
                                addSimpleExerciseToPreset(result, preset)
                            }
                            activeSheet = nil
                        },
                        exerciseToEditFields: exerciseToEditFields,
                        exerciseToEditType: exerciseToEdit?.type,
                        exerciseToEditIsLadderRung: exerciseToEdit?.ladderGroupID != nil
                    )
                    .parkSheetDetent($exerciseSheetHeight)
                    .onDisappear {
                        exerciseToEdit = nil
                    }
                }
            }

    }
}

#Preview {
    PresetScreen(
        preset: Preset(name: "Preset here")
    )
}
