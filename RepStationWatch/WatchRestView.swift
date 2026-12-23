import SwiftUI

/// The rest after a set: a countdown that fills the page, derived from `rest.endsAt`.
/// `WatchWorkout` plays the haptics and ends the rest at 0.
struct WatchRestView: View {
    let rest: WatchWorkout.Rest
    /// "Next: Dips · set 1 of 3 · 8 reps", nil when nothing is left on this card.
    let next: String?
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
            let remaining = Self.remaining(until: rest.endsAt, at: context.date)
            VStack(spacing: 4) {
                Text("REST")
                    .font(WatchTheme.label(12, semibold: true, relativeTo: .footnote))
                    .foregroundStyle(WatchTheme.lime)
                Text(Self.clock(remaining))
                    .font(WatchTheme.display(60, relativeTo: .largeTitle))
                    .foregroundStyle(WatchTheme.chalk)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(countsDown: true))
                if let next {
                    Text(next)
                        .font(WatchTheme.label(13, relativeTo: .footnote))
                        .foregroundStyle(WatchTheme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                Spacer(minLength: 2)
                Button("Skip rest", action: onSkip)
                    .buttonStyle(LimeButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Rest, \(remaining) seconds left")
        }
    }

    /// Whole seconds left, rounded up, never below 0.
    static func remaining(until endsAt: Date, at date: Date) -> Int {
        max(0, Int(ceil(endsAt.timeIntervalSince(date))))
    }

    /// "1:30", "0:05".
    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
