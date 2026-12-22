//
//  WorkoutHeader.swift
//  Workout__iOS
//

import SwiftUI

/// The workout header: close, day progress (tap for the plan) and elapsed time.
/// It is the same on every page, so the screen draws it once, fixed over the pages.
/// Its colour follows the current station's on-fill colour.
struct WorkoutHeader: View {
    static let height: CGFloat = ParkTheme.minTap

    let cards: [WorkoutCard]
    let currentIndex: Int
    let workoutStart: Date
    let ink: Color
    let onClose: () -> Void
    let onShowPlan: () -> Void
    /// False while a hold runs (see ActionRail.canPlan). The segments keep their look.
    var canShowPlan = true

    var body: some View {
        HStack(spacing: ParkTheme.grid) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(ink)
                    .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                    .background(ink.opacity(0.1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close workout")

            Button(action: onShowPlan) {
                HStack(spacing: 4) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                        Capsule()
                            .fill(ink.opacity(segmentOpacity(card: card, index: i)))
                            .frame(height: 4)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canShowPlan)
            .accessibilityLabel("Workout plan")
            .accessibilityValue("\(cards.filter(\.isComplete).count) of \(cards.count) exercises done")

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(context.date.timeIntervalSince(workoutStart))
                Text(seconds.elapsedClock)
                    .font(ParkTheme.display(30, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel("Workout time \(seconds.elapsedClock)")
            }
            .padding(.leading, ParkTheme.grid)
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Done = full, current = 60%, pending = 25%.
    private func segmentOpacity(card: WorkoutCard, index i: Int) -> Double {
        if i == currentIndex { return 0.6 }
        return card.isComplete ? 1 : 0.25
    }
}
