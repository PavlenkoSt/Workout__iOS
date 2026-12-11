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
    /// Colour of the remaining-time arc and of the full ring at zero.
    var accent: Color = ParkTheme.lime
    var size: CGFloat = 100
    var onRestEnd: () -> Void = {}
    /// Each change pulses the ring once (scale 1 → 1.08 → 1, 0.5 s). The screen bumps it
    /// together with the rest-end haptic. No pulse under Reduce Motion.
    var pulseTrigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let lineWidth: CGFloat = 8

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
        .keyframeAnimator(initialValue: CGFloat(1), trigger: pulseTrigger) { content, scale in
            content.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(ParkMotion.pulseScale, duration: ParkMotion.pulseHalf)
            CubicKeyframe(1, duration: ParkMotion.pulseHalf)
        }
        .contentShape(Circle())
        .onTapGesture { addTime() }
        .onLongPressGesture { timer.stop() }
    }

    private func ring(remaining: Int) -> some View {
        let duration = max(timer.duration, 1)
        let fraction = remaining > 0 ? CGFloat(remaining) / CGFloat(duration) : 1
        return ZStack {
            Circle()
                .stroke(ParkTheme.chalk.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: remaining)
            if remaining > 0 {
                VStack(spacing: 0) {
                    Text("Rest")
                        .font(ParkTheme.label(.caption, weight: .semibold))
                        .foregroundStyle(ParkTheme.secondaryText)
                    Text(remaining.minutesSeconds)
                        .font(ParkTheme.display(size * 0.3, relativeTo: .title))
                        .monospacedDigit()
                        .foregroundStyle(ParkTheme.chalk)
                    Text("of \(timer.duration.minutesSeconds)")
                        .font(ParkTheme.label(.caption2, weight: .semibold))
                        .foregroundStyle(ParkTheme.secondaryText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(lineWidth * 1.5)
            } else {
                Text("Go")
                    .font(ParkTheme.display(size * 0.36, relativeTo: .title))
                    .foregroundStyle(ParkTheme.chalk)
                    .minimumScaleFactor(0.6)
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
        .background(ParkTheme.rubber)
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
        .background(ParkTheme.rubber)
}
#endif
