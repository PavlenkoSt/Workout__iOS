//
//  PresetsHeader.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 16.12.2025.
//

import SwiftUI

/// Header of the "My workouts" section: the section title with "+ New", and a search field
/// under it. The field looks like a `ParkField`: 50 pt, surface fill, 1 pt rule border, 12 pt corners.
struct PresetsHeader: View {
    @Binding var searchText: String
    /// The search field shows only when there is something to search.
    var showsSearch: Bool = true
    var onNew: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.grid) {
            PlansSectionTitle(title: "My workouts") {
                Button(action: onNew) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("New")
                            .font(ParkTheme.label(.subheadline, weight: .semibold))
                    }
                    .foregroundStyle(ParkTheme.text)
                    .frame(minWidth: ParkTheme.minTap, minHeight: ParkTheme.minTap, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New workout")
                .accessibilityIdentifier("new_my_workout")
            }

            if showsSearch {
                HStack(spacing: ParkTheme.grid) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(ParkTheme.secondaryText)
                        .accessibilityHidden(true)

                    TextField("Search my workouts", text: $searchText)
                        .font(ParkTheme.label(.body))
                        .foregroundStyle(ParkTheme.text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ParkTheme.rule, lineWidth: 1)
                )
                .padding(.bottom, ParkTheme.grid)
            }
        }
    }
}

#Preview {
    @Previewable @State var searchText = ""
    PresetsHeader(searchText: $searchText)
        .padding(ParkTheme.margin)
        .background(ParkTheme.ground)
}
