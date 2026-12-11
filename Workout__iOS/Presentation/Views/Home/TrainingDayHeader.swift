//
//  TrainingDayHeader.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 30.11.2025.
//

import Foundation
import SwiftUI

private let dayTitleFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "EEEE, d MMM"
    return formatter
}()

/// Day title in Anton uppercase ("FRIDAY, 11 DEC"), the day summary, and trailing actions.
struct TrainingDayHeader<Trailing: View>: View {
    let selectedDate: Date
    /// "4 exercises · about 35 min"; nil for a day without exercises.
    let summary: String?
    let isComplete: Bool
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: ParkTheme.grid) {
            VStack(alignment: .leading, spacing: 2) {
                Text(dayTitleFormatter.string(from: selectedDate).uppercased())
                    .font(ParkTheme.display(34, relativeTo: .largeTitle))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)

                if let summary {
                    HStack(spacing: 6) {
                        Text(summary)
                            .font(ParkTheme.label(.subheadline))
                            .foregroundStyle(ParkTheme.secondaryText)
                        if isComplete {
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(ParkTheme.text)
                                .accessibilityLabel("Day complete")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                trailing()
            }
            // Small fixed-shape controls: they keep their circle and chip shape at AX sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

extension TrainingDayHeader where Trailing == EmptyView {
    init(selectedDate: Date, summary: String?, isComplete: Bool) {
        self.init(selectedDate: selectedDate, summary: summary, isComplete: isComplete) { EmptyView() }
    }
}

#Preview("Day header") {
    VStack(spacing: 24) {
        TrainingDayHeader(selectedDate: Date(), summary: "4 exercises · about 35 min", isComplete: false)
        TrainingDayHeader(selectedDate: Date(), summary: "2 exercises · about 15 min", isComplete: true)
        TrainingDayHeader(selectedDate: Date(), summary: nil, isComplete: false)
    }
    .padding()
    .background(ParkTheme.ground)
}
