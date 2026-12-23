import SwiftUI

/// After "End workout": the sets logged in this workout and its time, then "Done".
struct FinishedView: View {
    let summary: WatchWorkout.Summary
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text("Workout done")
                    .font(WatchTheme.label(16, semibold: true))
                    .foregroundStyle(WatchTheme.lime)
                    .accessibilityAddTraits(.isHeader)
                stat(value: "\(summary.sets)", label: summary.sets == 1 ? "set" : "sets")
                stat(value: Self.time(summary.duration), label: "time")
                Button("Done", action: onDone)
                    .buttonStyle(LimeButtonStyle())
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationBarBackButtonHidden(true)
        .containerBackground(WatchTheme.ink.gradient, for: .navigation)
    }

    private func stat(value: String, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value)
                .font(WatchTheme.display(34, relativeTo: .title))
                .foregroundStyle(WatchTheme.chalk)
                .monospacedDigit()
            Text(label)
                .font(WatchTheme.label(15, semibold: true))
                .foregroundStyle(WatchTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    /// "12:34" or "1:02:03".
    static func time(_ duration: TimeInterval) -> String {
        let total = max(0, Int(duration))
        let hours = total / 3600, minutes = total / 60 % 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}
