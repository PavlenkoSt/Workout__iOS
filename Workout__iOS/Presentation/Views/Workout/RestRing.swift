//
//  RestRing.swift
//  Workout__iOS
//

import SwiftUI

/// Rest countdown ring. Tap adds 15 s while it runs; long press stops it.
/// `onRestEnd` is called when the countdown crosses from above zero to zero
/// while the ring is on screen, never for a timer that was already expired.
struct RestRing: View {
    @ObservedObject var timer: RestTimer
    var size: CGFloat = 120
    var onRestEnd: () -> Void = {}

    private let lineWidth: CGFloat = 6

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer.remaining(at: context.date)
            ring(remaining: remaining)
                .onChange(of: remaining) { old, new in
                    if old > 0 && new == 0 { onRestEnd() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(remaining > 0 ? "Rest, \(remaining.minutesSeconds) left" : "Rest is over")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(remaining > 0 ? "Double-tap to add 15 seconds" : "")
                .accessibilityAction(named: "Add 15 seconds") { addTime() }
                .accessibilityAction(named: "Stop rest") { timer.stop() }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture { addTime() }
        .onLongPressGesture { timer.stop() }
    }

    private func ring(remaining: Int) -> some View {
        let duration = max(timer.duration, 1)
        let fraction = remaining > 0 ? CGFloat(remaining) / CGFloat(duration) : 1
        return ZStack {
            Circle()
                .stroke(WorkoutTheme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(remaining > 0 ? WorkoutTheme.ink : WorkoutTheme.accent,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            if remaining > 0 {
                VStack(spacing: 2) {
                    Text("Rest")
                        .font(WorkoutTheme.railLabel)
                        .foregroundStyle(WorkoutTheme.muted)
                    Text(remaining.minutesSeconds)
                        .font(WorkoutTheme.display(36))
                        .foregroundStyle(WorkoutTheme.ink)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text("of \(timer.duration.minutesSeconds)")
                        .font(WorkoutTheme.railLabel)
                        .foregroundStyle(WorkoutTheme.muted)
                }
            } else {
                Text("Go")
                    .font(WorkoutTheme.display(44))
                    .foregroundStyle(WorkoutTheme.ink)
            }
        }
        .padding(lineWidth / 2)
    }

    private func addTime() {
        // An expired restored timer must not get time added: that would
        // reschedule a stale notification.
        guard timer.isRunning(at: .now) else { return }
        timer.addTime(15)
    }
}

#if DEBUG
#Preview("Running, 0:48 of 2:00") {
    let timer = RestTimer(
        defaults: UserDefaults(suiteName: "preview.restRing.running")!,
        notifier: PreviewRestNotifier(),
        now: { Date().addingTimeInterval(-72) }
    )
    timer.start(seconds: 120, exerciseName: "Pull-ups")
    return RestRing(timer: timer)
        .padding()
        .background(WorkoutTheme.background)
}

#Preview("Go") {
    let timer = RestTimer(
        defaults: UserDefaults(suiteName: "preview.restRing.go")!,
        notifier: PreviewRestNotifier(),
        now: { Date().addingTimeInterval(-200) }
    )
    timer.start(seconds: 120, exerciseName: "Pull-ups")
    return RestRing(timer: timer)
        .padding()
        .background(WorkoutTheme.background)
}
#endif
