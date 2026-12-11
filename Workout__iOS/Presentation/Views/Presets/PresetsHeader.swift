//
//  PresetsHeader.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 16.12.2025.
//

import SwiftUI

/// Top of the Presets list: the "PRESETS" headline and a search field under it.
/// The tab hides the navigation bar, so this is the screen title. The field looks like a
/// `ParkField`: 50 pt, surface fill, 1 pt rule border, 12 pt corners.
struct PresetsHeader: View {
    @Binding var searchText: String

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.margin) {
            Text("PRESETS")
                .font(ParkTheme.display(34, relativeTo: .largeTitle))
                .foregroundStyle(ParkTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: ParkTheme.grid) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(ParkTheme.secondaryText)
                    .accessibilityHidden(true)

                TextField("Search", text: $searchText)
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
        }
    }
}

#Preview {
    @Previewable @State var searchText = ""
    PresetsHeader(searchText: $searchText)
        .padding(ParkTheme.margin)
        .background(ParkTheme.ground)
}
