//
//  WorkoutCardPage.swift
//  Workout__iOS
//

import SwiftUI

/// One full-height page of the workout feed: one exercise owns the screen.
struct WorkoutCardPage: View {
    let card: WorkoutCard
    let isCurrent: Bool
    let isLast: Bool
    let nextCard: WorkoutCard?
    @ObservedObject var viewModel: WorkoutViewModel
    @ObservedObject var timer: RestTimer
    let onLog: () -> Void
    let onAdvance: () -> Void
    let onFinish: () -> Void
    let onShowPlan: () -> Void
    let onShowReps: () -> Void
    let onRestEnd: () -> Void

    private var unit: String { card.kind == .seconds ? "sec" : "reps" }

    /// The value the next log will record.
    private var nextValue: Int? {
        guard let step = card.currentStep else { return nil }
        if isCurrent, let override = viewModel.valueOverride { return override }
        return step.target
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: WorkoutTheme.margin) {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                    caption
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: WorkoutTheme.grid * 2) {
                    ringSlot
                    Spacer(minLength: 0)
                    rail
                }
            }
            .padding(.bottom, WorkoutTheme.grid * 2)

            primaryButton
            upNextRow
        }
        .padding(.horizontal, WorkoutTheme.margin)
        .padding(.top, WorkoutTheme.grid)
        .background(alignment: .bottom) { scrim }
    }

    // MARK: Hero

    @ViewBuilder
    private var hero: some View {
        if card.kind == .session {
            Text(card.title)
                .font(WorkoutTheme.display(112))
                .foregroundStyle(WorkoutTheme.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.4)
                .accessibilityAddTraits(.isHeader)
        } else if let value = nextValue {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)")
                    .font(WorkoutTheme.display(240))
                    .foregroundStyle(WorkoutTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(value)))
                    .accessibilityLabel("Next set: \(value) \(unit)")
                Text(card.kind == .seconds ? "sec this set" : "reps this set")
                    .font(WorkoutTheme.label)
                    // Pull the label up into the display font's descender space.
                    .padding(.top, -WorkoutTheme.grid * 3)
                    .foregroundStyle(WorkoutTheme.muted)
                    .accessibilityHidden(true)
            }
        } else {
            Image(systemName: "checkmark")
                .font(.system(size: 144, weight: .black))
                .foregroundStyle(WorkoutTheme.ink)
                .padding(.top, WorkoutTheme.grid * 3)
                .accessibilityLabel("Exercise complete")
        }
    }

    @ViewBuilder
    private var ringSlot: some View {
        if isCurrent && timer.endsAt != nil {
            RestRing(timer: timer, size: 120, onRestEnd: onRestEnd)
        } else {
            Color.clear.frame(width: 120, height: 120)
                .accessibilityHidden(true)
        }
    }

    private var rail: some View {
        ActionRail(
            canUndo: card.exercises.contains { $0.setsDone > 0 },
            canOverride: card.kind != .session && !card.isComplete,
            canSkip: !isLast,
            overrideUnit: unit,
            onUndo: { viewModel.undoLastSet(in: card) },
            onReps: onShowReps,
            onSkip: onAdvance,
            onPlan: onShowPlan
        )
    }

    // MARK: Caption

    private var caption: some View {
        VStack(alignment: .leading, spacing: WorkoutTheme.grid) {
            if card.kind != .session {
                Text(card.title)
                    .font(WorkoutTheme.title)
                    .foregroundStyle(WorkoutTheme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            if let line = captionLine {
                Text(line)
                    .font(WorkoutTheme.label)
                    .foregroundStyle(WorkoutTheme.muted)
            }
            RungChips(card: card)
                .padding(.top, WorkoutTheme.grid / 2)
        }
    }

    private var captionLine: String? {
        if card.kind == .session {
            return card.summary.isEmpty ? nil : card.summary
        }
        return "\(card.summary) · \(card.doneTotal) of \(card.plannedTotal) \(unit)"
    }

    // MARK: Bottom

    private var primaryButton: some View {
        Button(action: primaryAction) {
            HStack(spacing: WorkoutTheme.grid) {
                Image(systemName: primarySymbol)
                    .font(.system(size: 20, weight: .bold))
                Text(primaryTitle)
                    .font(WorkoutTheme.button)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(WorkoutTheme.background)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(WorkoutTheme.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(primaryAccessibilityLabel)
    }

    private var primaryTitle: String {
        if card.isComplete { return isLast ? "Finish workout" : "Next exercise" }
        if card.kind == .session { return "Mark done" }
        let value = nextValue ?? 0
        return card.kind == .seconds ? "Log set · \(value) sec" : "Log set · \(value) reps"
    }

    private var primarySymbol: String {
        if card.isComplete { return isLast ? "flag.checkered" : "arrow.down" }
        return "checkmark"
    }

    private var primaryAccessibilityLabel: String {
        if card.isComplete { return isLast ? "Finish workout" : "Next exercise" }
        if card.kind == .session { return "Mark \(card.title) done" }
        return "Log set of \(nextValue ?? 0) \(unit)"
    }

    private func primaryAction() {
        if card.isComplete {
            isLast ? onFinish() : onAdvance()
        } else {
            onLog()
        }
    }

    @ViewBuilder
    private var upNextRow: some View {
        if let next = nextCard {
            Button(action: onAdvance) {
                HStack {
                    Text(upNextText(next))
                        .font(WorkoutTheme.label)
                        .foregroundStyle(WorkoutTheme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: WorkoutTheme.grid)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(WorkoutTheme.muted)
                }
                .frame(maxWidth: .infinity, minHeight: WorkoutTheme.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Color.clear.frame(height: WorkoutTheme.minTap)
                .accessibilityHidden(true)
        }
    }

    private func upNextText(_ next: WorkoutCard) -> String {
        next.kind == .session || next.summary.isEmpty
            ? "Up next: \(next.title)"
            : "Up next: \(next.title) · \(next.summary)"
    }

    // A soft scrim behind the caption and the thumb zone.
    private var scrim: some View {
        LinearGradient(
            colors: [WorkoutTheme.ink.opacity(0), WorkoutTheme.ink.opacity(0.06)],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: 320)
        .padding(.horizontal, -WorkoutTheme.margin)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Rung chips

/// One chip for every step. Done = white fill, current = accent fill,
/// pending = white outline. Fill vs outline separates done from pending
/// without colour alone.
private struct RungChips: View {
    let card: WorkoutCard

    var body: some View {
        let steps = card.steps
        let currentIndex = steps.firstIndex { !$0.isDone }
        ChipFlow(spacing: WorkoutTheme.grid) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                chip(text: card.kind == .session ? "\(index + 1)" : "\(step.target)",
                     isDone: step.isDone,
                     isCurrent: index == currentIndex)
                    .accessibilityLabel(chipAccessibility(index: index, step: step, isCurrent: index == currentIndex))
            }
        }
    }

    private func chip(text: String, isDone: Bool, isCurrent: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Text(text)
            .font(WorkoutTheme.display(20))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 2)
            .foregroundStyle(isDone || isCurrent ? WorkoutTheme.onAccent : WorkoutTheme.ink)
            .frame(width: 36, height: 36)
            .background {
                if isCurrent {
                    shape.fill(WorkoutTheme.accent)
                } else if isDone {
                    shape.fill(WorkoutTheme.ink)
                } else {
                    shape.strokeBorder(WorkoutTheme.ink, lineWidth: 1)
                }
            }
    }

    private func chipAccessibility(index: Int, step: WorkoutStep, isCurrent: Bool) -> String {
        let state = step.isDone ? "done" : (isCurrent ? "current" : "pending")
        if card.kind == .session { return "Set \(index + 1), \(state)" }
        let unit = card.kind == .seconds ? "seconds" : "reps"
        return "Set \(index + 1), \(step.target) \(unit), \(state)"
    }
}

/// Left-aligned wrapping row layout.
private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if !row.indices.isEmpty && needed > width {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
