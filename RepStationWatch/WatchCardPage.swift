import SwiftUI

/// One page of the pager: name → set line → big target with its unit → "Done" (or "Start hold").
/// A running rest or hold of this card fills the page instead.
struct WatchCardPage: View {
    let card: WatchCard
    let workout: WatchWorkout

    var body: some View {
        if let rest = workout.rest, rest.cardID == card.id {
            WatchRestView(rest: rest, next: card.nextStep.map { "Next: \(nextText($0))" }, onSkip: workout.stopRest)
        } else if let hold = workout.hold, hold.cardID == card.id {
            WatchHoldView(hold: hold) { workout.stopHold(card) }
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(card.title)
                .font(WatchTheme.label(16, semibold: true))
                .foregroundStyle(WatchTheme.chalk)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(card.setLine ?? "All done")
                .font(WatchTheme.label(13, semibold: true, relativeTo: .footnote))
                .foregroundStyle(card.setLine == nil ? WatchTheme.lime : WatchTheme.secondaryText)
            Spacer(minLength: 2)
            if let step = card.nextStep {
                if card.kind != .session {
                    target(step.target)
                }
                Spacer(minLength: 2)
                action(step)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(WatchTheme.lime)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Spacer(minLength: 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func target(_ value: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(value)")
                .font(WatchTheme.display(52, relativeTo: .largeTitle))
                .foregroundStyle(WatchTheme.chalk)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(card.unitLabel)
                .font(WatchTheme.label(15, semibold: true))
                .foregroundStyle(WatchTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Target \(value) \(card.kind == .seconds ? "seconds" : card.unitLabel)")
    }

    @ViewBuilder
    private func action(_ step: WatchStep) -> some View {
        if card.kind == .seconds {
            Button("Start hold") { workout.startHold(card) }
                .buttonStyle(LimeButtonStyle())
        } else {
            Button("Done") { workout.log(card, value: step.target) }
                .buttonStyle(LimeButtonStyle())
        }
    }

    /// "Dips · set 1 of 3 · 8 reps".
    private func nextText(_ step: WatchStep) -> String {
        let line = (card.setLine ?? "").lowercased()
        guard card.kind != .session else { return "\(card.title) · \(line)" }
        return "\(card.title) · \(line) · \(step.target) \(card.unitLabel)"
    }
}
