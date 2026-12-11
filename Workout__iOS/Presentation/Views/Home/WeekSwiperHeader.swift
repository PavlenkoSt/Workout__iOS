//
//  WeekSwiperHeader.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 29.11.2025.
//

import SwiftUI

/// Week range with previous / next week arrows.
struct WeekSwiperHeader: View {
    let onBackArrowClick: () -> Void
    let onForwardArrowClick: () -> Void
    let weekRangeText: () -> String

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: "Previous week", action: onBackArrowClick)

            Spacer(minLength: ParkTheme.grid)

            Text(weekRangeText())
                .font(ParkTheme.label(.subheadline, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: ParkTheme.grid)

            arrow("chevron.right", label: "Next week", action: onForwardArrowClick)
        }
        .padding(.horizontal, ParkTheme.grid)
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.3)) {
                action()
            }
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(ParkTheme.text)
                .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
