//
//  TrainingDayHeader.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 30.11.2025.
//

import SwiftUI

/// Day summary in Anton uppercase ("4 EXERCISES · ABOUT 35 MIN") with a check when the day is
/// complete, and trailing actions. The week strip above already shows the selected date.
struct TrainingDayHeader<Trailing: View>: View {
    /// "4 exercises · about 35 min"; nil for a day without exercises.
    let summary: String?
    let isComplete: Bool
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: ParkTheme.grid) {
            HStack(spacing: 6) {
                if let summary {
                    Text(summary.uppercased())
                        .font(ParkTheme.display(22, relativeTo: .title2))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .accessibilityLabel(summary)
                        .accessibilityAddTraits(.isHeader)
                    if isComplete {
                        Image(systemName: "checkmark")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(ParkTheme.text)
                            .accessibilityLabel("Day complete")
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
    init(summary: String?, isComplete: Bool) {
        self.init(summary: summary, isComplete: isComplete) { EmptyView() }
    }
}

#Preview("Day header") {
    VStack(spacing: 24) {
        TrainingDayHeader(summary: "4 exercises · about 35 min", isComplete: false)
        TrainingDayHeader(summary: "2 exercises · about 15 min", isComplete: true)
        TrainingDayHeader(summary: nil, isComplete: false)
    }
    .padding()
    .background(ParkTheme.ground)
}
