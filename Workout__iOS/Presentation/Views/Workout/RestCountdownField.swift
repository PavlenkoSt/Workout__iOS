//
//  RestCountdownField.swift
//  Workout__iOS
//

import SwiftUI

/// The station-field hero during a rest: the time left in large Anton ("1:24") over a thin bar
/// of the rest that is left. At zero it shows "GO". A tap does nothing; a long press stops the rest.
/// `onRestEnd` is called when the countdown crosses from above zero to zero while it is on
/// screen, never for a timer that was already expired.
struct RestCountdownField: View {
    @ObservedObject var timer: RestTimer
    let ink: Color
    let size: CGSize
    let cap: CGFloat
    var onRestEnd: () -> Void = {}
    /// Each change pulses the countdown once (scale 1 → 1.08 → 1). No pulse under Reduce Motion.
    var pulseTrigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let barHeight: CGFloat = 6

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer.remaining(at: context.date)
            content(remaining: remaining)
                .onChange(of: remaining) { old, new in
                    if old > 0 && new == 0 { onRestEnd() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(remaining > 0 ? "Rest, \(remaining.minutesSeconds) left" : "Rest is over")
                .accessibilityHint("Long press to stop the rest")
                .accessibilityAction(named: "Stop rest") { timer.stop() }
        }
        .frame(width: size.width, height: size.height, alignment: .bottomLeading)
        .contentShape(Rectangle())
        .onLongPressGesture { timer.stop() }
    }

    private func content(remaining: Int) -> some View {
        let text = remaining > 0 ? remaining.minutesSeconds : "GO"
        // A colon is about half a digit wide.
        let glyphs = CGFloat(text.filter(\.isNumber).count) + (text.contains(":") ? 0.5 : 0)
        let numberHeight = max(size.height - Self.barHeight - ParkTheme.grid * 2, 0)
        let fontSize = max(min(cap,
                               numberHeight / ParkTheme.antonDigitHeight,
                               size.width / (ParkTheme.antonDigitWidth * max(glyphs, 2) + 0.04)), 1)
        return VStack(alignment: .leading, spacing: ParkTheme.grid * 2) {
            Text(text)
                .font(ParkTheme.displayFitted(fontSize))
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.top, -(ParkTheme.antonAscent - ParkTheme.antonDigitHeight) * fontSize)
                .padding(.bottom, -ParkTheme.antonDescent * fontSize)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: pulseTrigger) { view, scale in
                    view.scaleEffect(reduceMotion ? 1 : scale, anchor: .bottomLeading)
                } keyframes: { _ in
                    CubicKeyframe(ParkMotion.pulseScale, duration: ParkMotion.pulseHalf)
                    CubicKeyframe(1, duration: ParkMotion.pulseHalf)
                }
            bar(remaining: remaining)
        }
    }

    private func bar(remaining: Int) -> some View {
        let fraction = remaining > 0 ? CGFloat(remaining) / CGFloat(max(timer.duration, 1)) : 0
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.22))
                Capsule().fill(ink)
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: remaining)
            }
        }
        .frame(height: Self.barHeight)
        .accessibilityHidden(true)
    }
}
