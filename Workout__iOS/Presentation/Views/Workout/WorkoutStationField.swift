//
//  WorkoutStationField.swift
//  Workout__iOS
//

import SwiftUI

/// Upper field of a workout page, in the station's powder-coat colour. It reads from the top
/// down: the exercise name, the set line ("Set 2 of 3"), then the large target with its unit.
/// During a rest on the current page the target gives way to the rest countdown; during a hold,
/// to the hold time. A session card shows its exercise-type icon in place of a number.
struct WorkoutStationField: View {
    let card: WorkoutCard
    let station: StationColor
    let history: ExerciseHistory
    /// The value the next log will record; nil when the card is complete.
    let nextValue: Int?
    let unit: String
    let isCurrent: Bool
    let topInset: CGFloat
    @ObservedObject var timer: RestTimer
    /// The hold on this card; while it runs, the hero shows the get-ready count or the held seconds.
    var hold = HoldTimer()
    let onRestEnd: () -> Void
    /// Bumped by the screen at each rest end; pulses the countdown.
    var restPulse: Int = 0

    /// Space kept under the number for the "Last time" (up to 2 lines) and "Best" rows:
    /// three footnote lines (17 pt each) plus the row and stack spacing. Grows with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) private var historySpace: CGFloat = 64
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.workoutCompact) private var isCompact

    private var ink: Color { station.onFill }
    private var icon: ExerciseIcon { ExerciseIcon(card: card) }
    private var isResting: Bool { isCurrent && timer.endsAt != nil && !hold.isActive }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The fixed WorkoutHeader and its band cover this space; it does not move with the
            // page. The extra gap keeps the name clear of the band's edge.
            Color.clear
                .frame(height: WorkoutHeader.height + ParkTheme.grid)
                .accessibilityHidden(true)
            titleBlock
                .padding(.top, isCompact ? ParkTheme.grid : ParkTheme.grid * 2)
            GeometryReader { proxy in
                if isResting {
                    RestCountdownField(timer: timer, ink: ink, size: proxy.size, cap: numberCap,
                                  onRestEnd: onRestEnd, pulseTrigger: restPulse)
                } else if let start = hold.startedAt, card.kind == .seconds, let target = nextValue {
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
            .padding(.top, isCompact ? ParkTheme.grid * 1.5 : ParkTheme.grid * 2.5)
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

    // MARK: Title

    /// "REST" (during a rest), the exercise name, and the set line.
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: isCompact ? 2 : 4) {
            if isResting {
                Text("REST")
                    .font(ParkTheme.display(isCompact ? 18 : 22, relativeTo: .title3))
                    .kerning(0.8)
                    .foregroundStyle(ink.opacity(0.8))
                    .accessibilityHidden(true)
            }
            Text(card.title.uppercased())
                .font(ParkTheme.display(nameSize, relativeTo: .largeTitle))
                .foregroundStyle(ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityLabel(card.title)
                .accessibilityAddTraits(.isHeader)
            Text(setLine)
                .font(ParkTheme.label(.subheadline, weight: .semibold))
                .foregroundStyle(ink.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var nameSize: CGFloat {
        if isResting { return isCompact ? 30 : 36 }
        return isCompact ? 38 : 46
    }

    /// "Set 2 of 3", "Step 3 of 4 · Ladder 1 → 4", "Set 1 of 3 · Hold", "Session".
    /// During a rest it says what comes next.
    private var setLine: String {
        if card.kind == .session { return card.isComplete ? "Session · Done" : "Session" }
        let steps = card.steps
        guard let position = steps.firstIndex(where: { !$0.isDone }) else {
            return "Done · \(card.doneTotal) \(unit)"
        }
        let total = steps.count
        let noun = card.isLadder ? "Step" : "Set"
        let stepText = "\(noun) \(position + 1) of \(total)"
        if isResting { return "Next: \(stepText.lowercased()) · \(steps[position].target) \(unit)" }
        if card.isLadder { return "\(stepText) · \(card.summary)" }
        return card.kind == .seconds ? "\(stepText) · Hold" : stepText
    }

    // MARK: Hero

    /// Session: the type icon. Reps and seconds: the set target with its unit, over the history rows.
    /// The number takes the full width; on iPad it has no point cap.
    @ViewBuilder
    private func hero(in size: CGSize) -> some View {
        let regular = horizontalSizeClass == .regular
        if card.kind == .session {
            let side = regular ? min(size.width, size.height) * 0.4 : min(96, size.width, size.height)
            ExerciseIconView(icon, size: max(side, 0), color: ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .accessibilityHidden(true)
        } else {
            VStack(alignment: .leading, spacing: ParkTheme.grid * 1.5) {
                target(width: size.width, height: numberHeight(in: size), cap: numberCap)
                historyLines
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// Height for the number: the hero minus the history rows.
    private func numberHeight(in size: CGSize) -> CGFloat {
        max(size.height - historySpace - ParkTheme.grid * 1.5, 0)
    }

    /// Font size limit for the number: none on iPad.
    private var numberCap: CGFloat { horizontalSizeClass == .regular ? .infinity : 220 }

    /// The set target with its unit beside it. `cap` limits the font size.
    @ViewBuilder
    private func target(width: CGFloat, height: CGFloat, cap: CGFloat) -> some View {
        if let value = nextValue {
            HeroTarget(value: value, unit: unit.uppercased(), ink: ink,
                       width: width, height: height, cap: cap)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("This set: \(value) \(unit)")
        } else {
            let glyph = max(min(cap == .infinity ? height * 0.6 : 120, height * 0.6, width * 0.8), 1)
            Image(systemName: "checkmark")
                .font(.system(size: glyph, weight: .black))
                .foregroundStyle(ink)
                .frame(width: max(width, 0), alignment: .bottomLeading)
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
        .foregroundStyle(ink.opacity(0.8))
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
}

/// The set target in fitted Anton with its unit ("REPS", "SEC") beside the number's foot.
/// The font fills `height` or the width left beside the unit, whichever is smaller, up to `cap`.
struct HeroTarget: View {
    let value: Int
    let unit: String
    let ink: Color
    let width: CGFloat
    let height: CGFloat
    let cap: CGFloat

    @ScaledMetric(relativeTo: .title) private var unitSize: CGFloat = 30

    var body: some View {
        let digits = CGFloat(String(value).count)
        let unitWidth = unitSize * 0.5 * CGFloat(unit.count) + ParkTheme.grid * 1.5
        let fontSize = max(min(cap,
                               height / ParkTheme.antonDigitHeight,
                               (width - unitWidth) / (ParkTheme.antonDigitWidth * digits + 0.04)), 1)
        HStack(alignment: .bottom, spacing: ParkTheme.grid * 1.5) {
            Text("\(value)")
                .font(ParkTheme.displayFitted(fontSize))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                // Crop the line box to the digit glyphs.
                .padding(.top, -(ParkTheme.antonAscent - ParkTheme.antonDigitHeight) * fontSize)
                .padding(.bottom, -ParkTheme.antonDescent * fontSize)
                .contentTransition(.numericText(value: Double(value)))
            Text(unit)
                .font(ParkTheme.displayFitted(unitSize))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.bottom, -ParkTheme.antonDescent * unitSize * 0.6)
        }
        .frame(width: max(width, 0), alignment: .bottomLeading)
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
