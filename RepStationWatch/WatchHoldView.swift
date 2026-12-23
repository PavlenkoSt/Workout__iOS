import SwiftUI

/// A running hold: 3-2-1, then the held seconds counting up, and "Stop".
/// The held seconds use the system text timer, so they keep counting with the wrist down (Always On).
struct WatchHoldView: View {
    let hold: WatchWorkout.Hold
    let onStop: () -> Void

    private var startedAt: Date { hold.timer.startedAt ?? Date() }
    private var holdStart: Date { startedAt.addingTimeInterval(TimeInterval(HoldTimer.getReadySeconds)) }

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            let phase = hold.timer.phase(at: context.date)
            VStack(spacing: 4) {
                Text(phase == .getReady ? "GET READY" : "HOLD")
                    .font(WatchTheme.label(12, semibold: true, relativeTo: .footnote))
                    .foregroundStyle(WatchTheme.lime)
                number(phase: phase, at: context.date)
                    .font(WatchTheme.display(64, relativeTo: .largeTitle))
                    .foregroundStyle(phase == .getReady ? WatchTheme.lime : WatchTheme.chalk)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                if phase == .holding {
                    Text("Target \(hold.target) s")
                        .font(WatchTheme.label(13, relativeTo: .footnote))
                        .foregroundStyle(hold.timer.holdElapsed(at: context.date) >= hold.target
                                         ? WatchTheme.lime : WatchTheme.secondaryText)
                }
                Spacer(minLength: 2)
                Button("Stop", action: onStop)
                    .buttonStyle(LimeButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func number(phase: HoldTimer.Phase, at date: Date) -> some View {
        switch phase {
        case .getReady:
            Text("\(hold.timer.getReadyRemaining(at: date))")
                .contentTransition(.numericText())
        case .holding, .idle:
            Text(timerInterval: holdStart...Date.distantFuture, countsDown: false, showsHours: false)
                .accessibilityLabel("Held time")
                .accessibilityValue(WatchRestView.spoken(seconds: hold.timer.holdElapsed(at: date)))
        }
    }
}
