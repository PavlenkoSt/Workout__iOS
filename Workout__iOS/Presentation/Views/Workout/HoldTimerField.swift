//
//  HoldTimerField.swift
//  Workout__iOS
//

import SwiftUI

/// The station-field hero while a hold runs: the get-ready count 3-2-1, then the held seconds
/// counting up past the target, with a progress bar to the target and the best hold.
/// Everything derives from the hold's start date, so it is right after backgrounding.
struct HoldTimerField: View {
    let hold: HoldTimer
    let target: Int
    let date: Date
    let ink: Color
    let best: String?
    let size: CGSize
    /// Height for the number and its label, the same as the target number uses.
    let numberHeight: CGFloat
    let cap: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let barHeight: CGFloat = 6

    private var phase: HoldTimer.Phase { hold.phase(at: date) }
    private var elapsed: Int { hold.holdElapsed(at: date) }

    /// Digits the font is fitted to: the target's digits or more, so the number keeps its size
    /// from 3-2-1 into the hold and only shrinks if the hold outgrows the target's width.
    private var digits: Int { max(String(target).count, String(elapsed).count) }

    var body: some View {
        VStack(alignment: .leading, spacing: ParkTheme.grid * 1.5) {
            if phase == .getReady {
                let count = hold.getReadyRemaining(at: date)
                HeroNumeral(value: count, digits: digits, caption: "Get ready", ink: ink,
                            width: size.width, height: numberHeight, cap: cap)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Get ready: \(count)")
            } else {
                HeroNumeral(value: elapsed, digits: digits, caption: "of \(target) s", ink: ink,
                            width: size.width, height: numberHeight, cap: cap)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Holding: \(elapsed) of \(target) seconds")
            }
            VStack(alignment: .leading, spacing: ParkTheme.grid) {
                progressBar
                if let best {
                    Text("Best: \(Text(best).font(ParkTheme.label(.footnote, weight: .bold)))")
                        .font(ParkTheme.label(.footnote, weight: .medium))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Share of the target held, 0 during get-ready, full from the target on.
    private var progress: CGFloat {
        guard phase == .holding, target > 0, let start = hold.startedAt else { return 0 }
        let held = date.timeIntervalSince(start) - TimeInterval(HoldTimer.getReadySeconds)
        return min(max(CGFloat(held) / CGFloat(target), 0), 1)
    }

    /// 6 pt bar in the station ink; the track is the same ink, faint.
    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.22))
                Capsule().fill(ink)
                    .frame(width: proxy.size.width * progress)
                    .animation(reduceMotion ? nil : .linear(duration: 0.2), value: progress)
            }
        }
        .frame(height: Self.barHeight)
        .accessibilityHidden(true)
    }
}
