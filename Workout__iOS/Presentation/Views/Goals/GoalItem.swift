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

            HStack {
                counterButton("−", label: "Decrease", action: {
                    guard goal.count > 0 else { return }
                    change(by: -1)
                })

                Spacer()

                counterButton("+", label: "Increase", action: { change(by: 1) })
            }
        }
        .padding(.vertical, ParkTheme.grid)
        .accessibilityElement(children: .contain)
    }

    private func counterButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(ParkTheme.onInverse)
                .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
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
