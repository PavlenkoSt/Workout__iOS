import SwiftUI

/// The rest after a set: a countdown that fills the page, from `rest.startedAt` to `rest.endsAt`.
/// The system text timer keeps counting with the wrist down (Always On).
/// `WatchWorkout` plays the haptics and ends the rest at 0.
struct WatchRestView: View {
    let rest: WatchWorkout.Rest
    /// "Next: Dips · set 1 of 3 · 8 reps", nil when nothing is left on this card.
    let next: String?
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            Text("REST")
                .font(WatchTheme.label(12, semibold: true, relativeTo: .footnote))
                .foregroundStyle(WatchTheme.lime)
            // The timeline only feeds VoiceOver; the text timer draws the seconds.
            TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
                Text(timerInterval: rest.startedAt...rest.endsAt, countsDown: true, showsHours: false)
                    .font(WatchTheme.display(60, relativeTo: .largeTitle))
                    .foregroundStyle(WatchTheme.chalk)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Rest time left")
                    .accessibilityValue(Self.spoken(seconds: Self.remaining(until: rest.endsAt, at: context.date)))
            }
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
    }

    /// Whole seconds left, rounded up, never below 0.
    static func remaining(until endsAt: Date, at date: Date) -> Int {
        max(0, Int(ceil(endsAt.timeIntervalSince(date))))
    }

    /// "1 minute, 29 seconds", for VoiceOver.
    static func spoken(seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
