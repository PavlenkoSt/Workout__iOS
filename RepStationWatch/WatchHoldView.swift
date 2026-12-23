import SwiftUI

/// A running hold: 3-2-1, then the held seconds counting up, and "Stop".
struct WatchHoldView: View {
    let hold: WatchWorkout.Hold
    let onStop: () -> Void

    var body: some View {
        TimelineView(.periodic(from: hold.timer.startedAt ?? Date(), by: 1)) { context in
            let phase = hold.timer.phase(at: context.date)
            VStack(spacing: 4) {
                Text(phase == .getReady ? "GET READY" : "HOLD")
                    .font(WatchTheme.label(12, semibold: true, relativeTo: .footnote))
                    .foregroundStyle(WatchTheme.lime)
                Text(number(phase: phase, at: context.date))
                    .font(WatchTheme.display(64, relativeTo: .largeTitle))
                    .foregroundStyle(phase == .getReady ? WatchTheme.lime : WatchTheme.chalk)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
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

    private func number(phase: HoldTimer.Phase, at date: Date) -> String {
        switch phase {
        case .getReady: return "\(hold.timer.getReadyRemaining(at: date))"
        case .holding, .idle: return "\(hold.timer.holdElapsed(at: date))"
        }
    }
}
