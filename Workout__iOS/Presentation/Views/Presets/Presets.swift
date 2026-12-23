//
//  Presets.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftData
import SwiftUI

/// Search and order of the user's own workouts (presets).
enum PresetsLogic {
    static func search(_ presets: [Preset], text: String) -> [Preset] {
        guard !text.isEmpty else { return presets }
        return presets.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    /// Moves the rows and writes the new `order` values; returns the moved list.
    static func move(_ presets: [Preset], fromOffsets source: IndexSet, toOffset destination: Int) -> [Preset] {
        var moved = presets
        moved.move(fromOffsets: source, toOffset: destination)
        for (newIndex, preset) in moved.enumerated() where preset.order != newIndex {
            preset.order = newIndex
        }
        return moved
    }
}

/// "My workouts": the user's presets as one section of the Plans list. The header has
/// "+ New" and the search field; rows open the preset screen, swipe to edit or delete,
/// and move with a long press (not while a search is active).
struct PresetsSection: View {
    var presets: [Preset]
    @Binding var searchText: String
    var onNew: () -> Void = {}
    var onEdit: (Preset) -> Void = { _ in }
    var onDelete: (Preset) -> Void = { _ in }
    var onReorder: ([Preset]) -> Void = { _ in }

    private var presetsWithSearch: [Preset] {
        PresetsLogic.search(presets, text: searchText)
    }

    private func handleMove(from source: IndexSet, to destination: Int) {
        guard searchText.isEmpty else { return }
        onReorder(PresetsLogic.move(presetsWithSearch, fromOffsets: source, toOffset: destination))
    }

    private func row(_ preset: Preset) -> some View {
        NavigationLink(value: PlansRoute.myWorkout(preset.persistentModelID)) {
            PresetItem(preset: preset)
        }
        .listRowBackground(ParkTheme.surface)
        .listRowSeparatorTint(ParkTheme.rule)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                onDelete(preset)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                onEdit(preset)
            } label: {
                Label("Edit", systemImage: "square.and.pencil")
            }
            .tint(ParkTheme.steelDark)
        }
    }

    var body: some View {
        Section {
            if presetsWithSearch.isEmpty {
                Text(presets.isEmpty ? "No workouts yet" : "Workouts not found")
                    .font(ParkTheme.label(.headline, weight: .semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, ParkTheme.grid)
                    .listRowBackground(ParkTheme.surface)
            }
            ForEach(presetsWithSearch) { preset in
                row(preset)
            }
            .onMove(perform: handleMove)
            .moveDisabled(!searchText.isEmpty)
        } header: {
            // A section header, not a row: inset-grouped rows are clipped to the
            // section's rounded corners.
            PresetsHeader(searchText: $searchText, showsSearch: !presets.isEmpty, onNew: onNew)
                .textCase(nil)
                .listRowInsets(EdgeInsets())
                .padding(.bottom, ParkTheme.grid)
        }
    }
}

#Preview {
    @Previewable @State var searchText = ""
    List {
        PresetsSection(
            presets: [
                Preset(name: "Bar training"),
                Preset(name: "Handbalance training"),
            ],
            searchText: $searchText
        )
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .background(ParkTheme.ground)
}
