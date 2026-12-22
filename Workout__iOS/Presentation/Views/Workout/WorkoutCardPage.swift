//
//  WorkoutCardPage.swift
//  Workout__iOS
//

import SwiftUI

/// One full-height page of the workout feed: one exercise owns the screen as a park station.
/// Upper field in the station colour, lower field on rubber ground.
struct WorkoutCardPage: View {
    let card: WorkoutCard
    let index: Int
    let cards: [WorkoutCard]
    let station: StationColor
    let nextStation: StationColor?
    let history: ExerciseHistory
    let isCurrent: Bool
    let safeArea: EdgeInsets
    @ObservedObject var viewModel: WorkoutViewModel
    @ObservedObject var timer: RestTimer
    /// The hold on this card (idle unless a hold runs).
    var hold = HoldTimer()
    let onLog: () -> Void
    var onStartHold: () -> Void = {}
    var onStopHold: () -> Void = {}
    let onAdvance: () -> Void
    let onFinish: () -> Void
    let onShowPlan: () -> Void
    let onRestEnd: () -> Void
    var restPulse: Int = 0

    private var isLast: Bool { index == cards.count - 1 }
    private var nextCard: WorkoutCard? { isLast ? nil : cards[index + 1] }
    private var unit: String { card.kind == .seconds ? "sec" : "reps" }

    /// The value the next log will record.
    private var nextValue: Int? { card.currentStep?.target }

    var body: some View {
        VStack(spacing: 0) {
            WorkoutStationField(
                card: card,
                index: index,
                cards: cards,
                station: station,
                history: history,
                nextValue: nextValue,
                unit: unit,
                isLast: isLast,
                topInset: safeArea.top,
                hold: hold,
                onShowPlan: onShowPlan,
                onUndo: { viewModel.undoLastSet(in: card) },
                onSkip: onAdvance
            )
            WorkoutRubberField(
                card: card,
                station: station,
                nextCard: nextCard,
                nextStation: nextStation,
                nextValue: nextValue,
                unit: unit,
                isCurrent: isCurrent,
                isLast: isLast,
                bottomInset: safeArea.bottom,
                timer: timer,
                hold: hold,
                onLog: onLog,
                onStartHold: onStartHold,
                onStopHold: onStopHold,
                onAdvance: onAdvance,
                onFinish: onFinish,
                onRestEnd: onRestEnd,
                restPulse: restPulse
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .background { SpeckleGround(base: ParkTheme.rubber, speck: ParkTheme.chalk.opacity(0.3), density: 0.05) }
    }
}
