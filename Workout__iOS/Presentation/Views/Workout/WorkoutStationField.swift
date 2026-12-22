//
//  WorkoutStationField.swift
//  Workout__iOS
//

import SwiftUI

/// Upper field of a workout page: the station's powder-coat colour with the set target, history and the action rail. A session card shows its
/// exercise-type icon in place of a number.
struct WorkoutStationField: View {
    let card: WorkoutCard
    let index: Int
    let cards: [WorkoutCard]
    let station: StationColor
    let history: ExerciseHistory
    /// The value the next log will record; nil when the card is complete.
    let nextValue: Int?
    let unit: String
    let isLast: Bool
    let topInset: CGFloat
    /// The hold on this card; while it runs, the hero shows the get-ready count or the held seconds.
    var hold = HoldTimer()
    let onShowPlan: () -> Void
    let onUndo: () -> Void
    let onSkip: () -> Void

    /// Space kept under the number for the "Last time" (up to 2 lines) and "Best" rows:
    /// three footnote lines (17 pt each) plus the row and stack spacing. Grows with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) private var historySpace: CGFloat = 64
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.workoutCompact) private var isCompact

    private var ink: Color { station.onFill }
    private var icon: ExerciseIcon { ExerciseIcon(card: card) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The fixed WorkoutHeader and its band cover this space; it does not move with the
            // page. The extra gap keeps the label and the rail clear of the band's edge.
            Color.clear
                .frame(height: WorkoutHeader.height + ParkTheme.grid)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: ParkTheme.grid) {
                VStack(alignment: .leading, spacing: ParkTheme.grid * 1.5) {
                    Text("Exercise \(index + 1) of \(cards.count)")
                        .font(ParkTheme.label(.subheadline, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .padding(.leading, ParkTheme.minTap + ParkTheme.grid)
                    GeometryReader { proxy in
                        if let start = hold.startedAt, card.kind == .seconds, let target = nextValue {
                            // Redrawn 5 times a second from the start date; on whole seconds too.
                            TimelineView(.periodic(from: start, by: 0.2)) { context in
                                HoldTimerField(
                                    hold: hold, target: target, date: context.date, ink: ink,
                                    best: history.best, size: proxy.size,
                                    numberHeight: numberHeight(in: proxy.size), cap: numberCap
                                )
                            }
                        } else {
                            hero(in: proxy.size)
                        }
                    }
                }
                rail
            }
        }
        .padding(.top, topInset)
        .padding(.horizontal, ParkTheme.margin)
        .padding(.bottom, isCompact ? ParkTheme.grid * 1.5 : ParkTheme.grid * 2.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous)
                .fill(station.fill)
        }
    }

    // MARK: Hero

    /// Session: the type icon, centred. Reps and seconds: the set target over the history rows.
    /// The number takes the full width; on iPad it has no point cap.
    @ViewBuilder
    private func hero(in size: CGSize) -> some View {
        let regular = horizontalSizeClass == .regular
        if card.kind == .session {
            let side = regular ? min(size.width, size.height) * 0.6 : min(160, size.width, size.height)
            ExerciseIconView(icon, size: max(side, 0), color: ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: ParkTheme.grid * 1.5) {
                target(width: size.width, height: numberHeight(in: size), cap: numberCap)
                historyLines
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Height for the number and its label: the hero minus the history rows.
    private func numberHeight(in size: CGSize) -> CGFloat {
        max(size.height - historySpace - ParkTheme.grid * 1.5, 0)
    }

    /// Font size limit for the number: none on iPad.
    private var numberCap: CGFloat { horizontalSizeClass == .regular ? .infinity : 260 }

    /// The set target. `cap` limits the font size.
    @ViewBuilder
    private func target(width: CGFloat, height: CGFloat, cap: CGFloat) -> some View {
        if let value = nextValue {
            HeroNumeral(value: value, digits: String(value).count,
                        caption: card.kind == .seconds ? "sec this set" : "reps this set",
                        ink: ink, width: width, height: height, cap: cap)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Next set: \(value) \(unit)")
        } else {
            let glyph = max(min(cap == .infinity ? height * 0.6 : 120, height * 0.6, width * 0.8), 1)
            Image(systemName: "checkmark")
                .font(.system(size: glyph, weight: .black))
                .foregroundStyle(ink)
                .frame(width: max(width, 0), alignment: .topLeading)
                .accessibilityLabel("Exercise complete")
        }
    }

    /// Both rows always take their space, so the layout does not jump when history loads.
    private var historyLines: some View {
        VStack(alignment: .leading, spacing: 2) {
            // A long "Last time" wraps to a second line before it scales or truncates.
            historyRow(prefix: "Last time:", value: history.lastTime, lines: 2)
            historyRow(prefix: "Best:", value: history.best, lines: 1)
        }
        .foregroundStyle(ink)
    }

    private func historyRow(prefix: String, value: String?, lines: Int) -> some View {
        Text("\(prefix) \(Text(value ?? " ").font(ParkTheme.label(.footnote, weight: .bold)))")
            .font(ParkTheme.label(.footnote, weight: .medium))
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: true)
            .minimumScaleFactor(0.7)
            .opacity(value == nil ? 0 : 1)
            .accessibilityHidden(value == nil)
    }

    private var rail: some View {
        ActionRail(
            tint: ink,
            // Undo under a running hold would reopen another step under it.
            canUndo: !hold.isActive && card.exercises.contains { $0.setsDone > 0 },
            canSkip: !isLast,
            canPlan: !hold.isActive,
            onUndo: onUndo,
            onSkip: onSkip,
            onPlan: onShowPlan
        )
    }
}

/// The fitted Anton hero number over its label. The font fills `height` or the width of
/// `digits` digits, whichever is smaller, up to `cap`.
struct HeroNumeral: View {
    let value: Int
    let digits: Int
    let caption: String
    let ink: Color
    let width: CGFloat
    let height: CGFloat
    let cap: CGFloat

    /// Space kept under the number for its label.
    static let labelSpace: CGFloat = 32

    var body: some View {
        let fontSize = max(min(cap,
                               (height - Self.labelSpace) / ParkTheme.antonDigitHeight,
                               width / (ParkTheme.antonDigitWidth * CGFloat(digits) + 0.04)), 1)
        VStack(alignment: .leading, spacing: ParkTheme.grid) {
            Text("\(value)")
                .font(ParkTheme.displayFitted(fontSize))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                // Crop the line box to the digit glyphs.
                .padding(.top, -(ParkTheme.antonAscent - ParkTheme.antonDigitHeight) * fontSize)
                .padding(.bottom, -ParkTheme.antonDescent * fontSize)
                .contentTransition(.numericText(value: Double(value)))
            Text(caption)
                .font(ParkTheme.label(.subheadline, weight: .bold))
                .foregroundStyle(ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .frame(width: max(width, 0), alignment: .topLeading)
    }
}
