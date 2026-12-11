//
//  GoalItem.swift
//  Workout__iOS
//
//  Created by Stanislav Pavlenko on 13.12.2025.
//

import SwiftUI

/// One goal row: name and unit, the Anton count, a progress track and the − / + buttons.
struct GoalItem: View {
    var goal: Goal
    var onGoalChanged: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Diameter of the − and + circles: 44 pt at the default text size, larger with Dynamic Type.
    @ScaledMetric(relativeTo: .title2) private var counterSize: CGFloat = ParkTheme.minTap

    private var isCompleted: Bool { goal.status == .completed }

    private var accent: Color {
        isCompleted ? ParkTheme.parkGreen : ParkTheme.text
    }

    private var changeAnimation: Animation? {
        reduceMotion ? nil : .bouncy(duration: 0.2)
    }

    private func change(by delta: Int) {
        withAnimation(changeAnimation) {
            goal.count += delta
        }
        onGoalChanged()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: ParkTheme.grid) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name)
                        .font(ParkTheme.label(.title3, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(1)

                    Text(getGoalUnitName(unit: goal.unit))
                        .font(ParkTheme.label(.caption))
                        .foregroundStyle(ParkTheme.secondaryText)
                }

                Spacer(minLength: ParkTheme.grid)

                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(ParkTheme.parkGreen)
                        .accessibilityHidden(true)
                }

                Text("\(goal.count)/\(goal.targetCount)")
                    .font(ParkTheme.display(24, relativeTo: .title2))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(ParkTheme.rule)
                    Capsule()
                        .fill(accent)
                        .frame(
                            width: proxy.size.width
                                * GoalsLogic.progress(count: goal.count, target: goal.targetCount)
                        )
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            // The pair sits in the centre of the row: the floating add button covers the
            // trailing edge of the screen and the Pro chip the leading edge.
            HStack(spacing: ParkTheme.margin * 2) {
                counterButton("−", label: "Decrease", action: decrease)
                counterButton("+", label: "Increase", action: increase)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, ParkTheme.grid)
        // VoiceOver reads the row as one element and swipes up or down to change the count.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: increase()
            case .decrement: decrease()
            @unknown default: break
            }
        }
    }

    /// "Pull ups, 5 of 15 reps".
    private var accessibilityText: String {
        "\(goal.name), \(goal.count) of \(goal.targetCount) \(getGoalUnitName(unit: goal.unit).lowercased())"
    }

    private func increase() {
        change(by: 1)
    }

    private func decrease() {
        guard goal.count > 0 else { return }
        change(by: -1)
    }

    private func counterButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(.title2, weight: .bold))
                .foregroundStyle(ParkTheme.onInverse)
                .frame(width: counterSize, height: counterSize)
                .background(ParkTheme.inverse, in: Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

#Preview {
    List {
        GoalItem(goal: Goal(name: "Pull ups", count: 5, targetCount: 15, unit: .reps))
        GoalItem(goal: Goal(name: "Plank", count: 60, targetCount: 60, unit: .sec))
    }
}
