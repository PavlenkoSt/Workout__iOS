//
//  WorkoutStationField.swift
//  Workout__iOS
//

import SwiftUI

/// Upper field of a workout page: the station's powder-coat colour with day progress,
/// elapsed time, the set target, the exercise pictogram, history and the action rail.
struct WorkoutStationField: View {
    let card: WorkoutCard
    let index: Int
    let cards: [WorkoutCard]
    let station: StationColor
    let history: ExerciseHistory
    let workoutStart: Date
    /// The value the next log will record; nil when the card is complete.
    let nextValue: Int?
    let unit: String
    let isLast: Bool
    let topInset: CGFloat
    let onClose: () -> Void
    let onShowPlan: () -> Void
    let onUndo: () -> Void
    let onShowReps: () -> Void
    let onSkip: () -> Void

    /// Space kept under the pictogram for the "Last time" (up to 2 lines) and "Best" rows:
    /// three footnote lines (17 pt each) plus the row and stack spacing. Grows with Dynamic Type.
    @ScaledMetric(relativeTo: .footnote) private var historySpace: CGFloat = 64
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var ink: Color { station.onFill }
    private var pictogram: Pictogram {
        Pictogram.forExercise(name: card.title, type: card.exercises.first?.type ?? .dynamic)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            HStack(alignment: .top, spacing: ParkTheme.grid) {
                VStack(alignment: .leading, spacing: ParkTheme.grid * 1.5) {
                    Text("Exercise \(index + 1) of \(cards.count)")
                        .font(ParkTheme.label(.subheadline, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                        .padding(.leading, ParkTheme.minTap + ParkTheme.grid)
                    GeometryReader { proxy in
                        hero(in: proxy.size)
                    }
                }
                rail
            }
        }
        .padding(.top, topInset)
        .padding(.horizontal, ParkTheme.margin)
        .padding(.bottom, ParkTheme.grid * 2.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous)
                .fill(station.fill)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: ParkTheme.grid) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(ink)
                    .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                    .background(ink.opacity(0.1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close workout")

            Button(action: onShowPlan) {
                HStack(spacing: 4) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { i, other in
                        Capsule()
                            .fill(ink.opacity(segmentOpacity(card: other, index: i)))
                            .frame(height: 4)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Workout plan")
            .accessibilityValue("\(cards.filter(\.isComplete).count) of \(cards.count) exercises done")

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(context.date.timeIntervalSince(workoutStart))
                Text(seconds.elapsedClock)
                    .font(ParkTheme.display(30, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel("Workout time \(seconds.elapsedClock)")
            }
            .padding(.leading, ParkTheme.grid)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Done = full, current = 60%, pending = 25%.
    private func segmentOpacity(card other: WorkoutCard, index i: Int) -> Double {
        if i == index { return 0.6 }
        return other.isComplete ? 1 : 0.25
    }

    // MARK: Hero

    @ViewBuilder
    private func hero(in size: CGSize) -> some View {
        if horizontalSizeClass == .regular {
            regularHero(in: size)
        } else if card.kind == .session {
            PictogramView(pictogram, size: max(min(220, size.width, size.height), 0), color: ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let figure = max(min(180, size.height - historySpace, size.width * 0.56), 0)
            HStack(alignment: .top, spacing: ParkTheme.grid) {
                target(width: size.width - figure - ParkTheme.grid, height: size.height, cap: 240)
                VStack(alignment: .leading, spacing: ParkTheme.grid) {
                    PictogramView(pictogram, size: figure, color: ink)
                    historyLines
                }
                .frame(width: figure, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// iPad (regular width): the number and the figure scale from the field height, with no
    /// point caps, and sit side by side as one group in the centre of the field.
    @ViewBuilder
    private func regularHero(in size: CGSize) -> some View {
        if card.kind == .session {
            PictogramView(pictogram, size: max(min(size.width, size.height) * 0.8, 0), color: ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let spacing = ParkTheme.grid * 3
            let figure = max(min((size.height - historySpace) * 0.7, size.width * 0.42), 0)
            // The number (with its label) is as tall as the figure column (figure + history).
            let targetHeight = figure + historySpace + Self.targetLabelSpace
            HStack(alignment: .top, spacing: spacing) {
                target(width: size.width - figure - spacing, height: targetHeight,
                       cap: .infinity, hugsNumber: true)
                VStack(alignment: .leading, spacing: ParkTheme.grid) {
                    PictogramView(pictogram, size: figure, color: ink)
                    historyLines
                }
                .frame(width: figure, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private static let targetLabelSpace: CGFloat = 32

    /// The set target. `cap` limits the font size; `hugsNumber` shrinks the frame to the number
    /// (and its label), so the iPad hero can centre number and figure as one group.
    @ViewBuilder
    private func target(width: CGFloat, height: CGFloat, cap: CGFloat,
                        hugsNumber: Bool = false) -> some View {
        let labelSpace = Self.targetLabelSpace
        if let value = nextValue {
            let digits = CGFloat(String(value).count)
            let fontSize = max(min(cap,
                                   (height - labelSpace) / ParkTheme.antonDigitHeight,
                                   width / (ParkTheme.antonDigitWidth * digits + 0.04)), 1)
            let frameWidth = hugsNumber
                ? min(max(fontSize * (ParkTheme.antonDigitWidth * digits + 0.04), 120), width)
                : width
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
                Text(card.kind == .seconds ? "sec this set" : "reps this set")
                    .font(ParkTheme.label(.subheadline, weight: .bold))
                    .foregroundStyle(ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: max(frameWidth, 0), alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Next set: \(value) \(unit)")
        } else {
            let glyph = max(min(hugsNumber ? height * 0.6 : 120, height * 0.6, width * 0.8), 1)
            Image(systemName: "checkmark")
                .font(.system(size: glyph, weight: .black))
                .foregroundStyle(ink)
                .frame(width: max(hugsNumber ? min(glyph * 1.2, width) : width, 0), alignment: .topLeading)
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
            canUndo: card.exercises.contains { $0.setsDone > 0 },
            canOverride: card.kind != .session && !card.isComplete,
            canSkip: !isLast,
            overrideUnit: unit,
            onUndo: onUndo,
            onReps: onShowReps,
            onSkip: onSkip,
            onPlan: onShowPlan
        )
    }
}
