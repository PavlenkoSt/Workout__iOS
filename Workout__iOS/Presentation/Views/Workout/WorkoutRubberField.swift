//
//  WorkoutRubberField.swift
//  Workout__iOS
//

import SwiftUI

/// Lower field of a workout page on rubber ground: the steel bar with the sets, a short
/// "Undo" notice after each log, the one main button and the Next row.
struct WorkoutRubberField: View {
    let card: WorkoutCard
    let station: StationColor
    let nextCard: WorkoutCard?
    let nextStation: StationColor?
    let nextValue: Int?
    let unit: String
    let isLast: Bool
    let bottomInset: CGFloat
    /// The hold on this card; while it runs, the ladder and the Log slab become one Stop slab.
    var hold = HoldTimer()
    let onLog: () -> Void
    var onStartHold: () -> Void = {}
    /// Stop: logs the held seconds, or cancels during get-ready.
    var onStopHold: () -> Void = {}
    let onAdvance: () -> Void
    let onFinish: () -> Void
    let onUndo: () -> Void

    @Environment(\.workoutCompact) private var isCompact
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// True for a few seconds after a log: the notice offers "Undo".
    @State private var isShowingUndo = false
    /// Restarts the notice's timer at each new log.
    @State private var undoToken = 0

    private var stackSpacing: CGFloat { isCompact ? ParkTheme.grid : ParkTheme.grid * 1.5 }
    private var noticeHeight: CGFloat { isCompact ? 32 : 36 }
    private static let undoSeconds: Double = 4

    var body: some View {
        VStack(alignment: .leading, spacing: stackSpacing) {
            VStack(alignment: .leading, spacing: stackSpacing) {
                if card.kind != .session {
                    SteelLadderBar(
                        steps: card.steps,
                        currentIndex: card.steps.firstIndex { !$0.isDone },
                        station: station,
                        unit: unit,
                        // Straight sets share one target: the large number already says it.
                        showsNumbers: card.isLadder
                    )
                }
                undoNotice
                primaryButton
            }
            // Kept in the layout under the Stop slab, so the page does not move.
            .opacity(hold.isActive ? 0 : 1)
            .accessibilityHidden(hold.isActive)
            .overlay {
                if let start = hold.startedAt {
                    TimelineView(.periodic(from: start, by: 0.2)) { context in
                        stopSlab(canLog: hold.holdElapsed(at: context.date) >= 1)
                    }
                }
            }
            upNextRow
        }
        .padding(.horizontal, ParkTheme.margin)
        .padding(.top, isCompact ? ParkTheme.grid * 1.5 : ParkTheme.grid * 2.5)
        .padding(.bottom, max(bottomInset, ParkTheme.grid))
        .onChange(of: loggedCount) { old, new in
            if new > old {
                undoToken += 1
                isShowingUndo = true
            } else {
                isShowingUndo = false
            }
        }
        .task(id: undoToken) {
            guard isShowingUndo else { return }
            try? await Task.sleep(for: .seconds(Self.undoSeconds))
            guard !Task.isCancelled else { return }
            isShowingUndo = false
        }
    }

    // MARK: Undo notice

    /// "Set 2 logged · Undo" for a few seconds after a log. Its slot always keeps its height,
    /// so the button does not move when the notice comes and goes.
    private var undoNotice: some View {
        ZStack {
            if isShowingUndo {
                Button(action: {
                    isShowingUndo = false
                    onUndo()
                }) {
                    HStack(spacing: ParkTheme.grid * 1.5) {
                        Text(loggedText)
                            .foregroundStyle(ParkTheme.chalk)
                        Text("Undo")
                            .foregroundStyle(ParkTheme.lime)
                    }
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, ParkTheme.margin)
                    .frame(minHeight: noticeHeight)
                    .background(ParkTheme.chalk.opacity(0.12), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(loggedText). Undo")
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .frame(maxWidth: .infinity, minHeight: noticeHeight)
        .animation(reduceMotion ? ParkMotion.reducedFade : .smooth(duration: 0.25), value: isShowingUndo)
    }

    private var loggedText: String {
        if card.kind == .session { return "Marked done" }
        let done = card.steps.filter(\.isDone).count
        if card.kind == .seconds { return "Hold \(done) logged" }
        return card.isLadder ? "Step \(done) logged" : "Set \(done) logged"
    }

    // MARK: Log button

    private var primaryButton: some View {
        Button(action: primaryAction) {
            primaryTitle
                .font(ParkTheme.display(isCompact ? 24 : 28, relativeTo: .title2))
                .textCase(.uppercase)
                .foregroundStyle(station.onFill)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, ParkTheme.margin)
                .frame(maxWidth: .infinity, minHeight: isCompact ? 56 : 64)
                .background(station.fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(primaryAccessibilityLabel)
        // Follows the data: fires when the logged count grows, not on undo or advance.
        .sensoryFeedback(.impact(weight: .medium), trigger: loggedCount) { old, new in new > old }
    }

    /// Sets logged on this card.
    private var loggedCount: Int { card.exercises.reduce(0) { $0 + $1.setsDone } }

    private var primaryTitle: Text {
        if card.isComplete { return Text(isLast ? "Finish workout" : "Next exercise") }
        if card.kind == .seconds { return Text("Start hold") }
        return Text("Done \(Image(systemName: "checkmark"))")
    }

    private var primaryAccessibilityLabel: String {
        if card.isComplete { return isLast ? "Finish workout" : "Next exercise" }
        if card.kind == .session { return "Mark \(card.title) done" }
        // The large number above says the value; the button confirms the set.
        if card.kind == .seconds { return "Start hold of \(nextValue ?? 0) seconds" }
        return "Log set of \(nextValue ?? 0) \(unit)"
    }

    private func primaryAction() {
        if card.isComplete {
            isLast ? onFinish() : onAdvance()
        } else if card.kind == .seconds {
            onStartHold()
        } else {
            onLog()
        }
    }

    // MARK: Stop slab

    /// One large slab over the ladder and the Log slab: "Stop" logs the hold once a whole second
    /// is held; before that (get-ready and the first second) "Cancel" ends it with nothing logged.
    private func stopSlab(canLog: Bool) -> some View {
        let isGetReady = !canLog
        return Button(action: onStopHold) {
            HStack(spacing: ParkTheme.grid * 1.5) {
                Image(systemName: isGetReady ? "xmark" : "stop.fill")
                    .font(.title2.weight(.bold))
                    .accessibilityHidden(true)
                Text(isGetReady ? "Cancel" : "Stop")
                    .font(ParkTheme.label(isCompact ? .title2 : .title, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(station.onFill)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 64)
            .background(station.fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isGetReady ? "Cancel hold" : "Stop hold")
    }

    // MARK: Up next

    private var upNextHeight: CGFloat { isCompact ? 44 : 56 }

    @ViewBuilder
    private var upNextRow: some View {
        if let next = nextCard {
            Button(action: onAdvance) {
                HStack(spacing: ParkTheme.grid * 1.5) {
                    StationChip(
                        station: nextStation ?? .steel,
                        icon: ExerciseIcon(card: next),
                        size: 24
                    )
                    Text("Next: \(Text(upNextName(next)).font(ParkTheme.label(.subheadline, weight: .semibold)).foregroundStyle(ParkTheme.chalk))")
                        .font(ParkTheme.label(.subheadline, weight: .medium))
                        .foregroundStyle(ParkTheme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: ParkTheme.grid)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ParkTheme.secondaryText)
                }
                .padding(.horizontal, ParkTheme.grid * 1.5)
                .frame(maxWidth: .infinity, minHeight: upNextHeight)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(ParkTheme.chalk.opacity(0.14), lineWidth: 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next: \(upNextName(next))")
        } else {
            Color.clear.frame(height: upNextHeight)
                .accessibilityHidden(true)
        }
    }

    private func upNextName(_ next: WorkoutCard) -> String {
        next.kind == .session || next.summary.isEmpty ? next.title : "\(next.title) · \(next.summary)"
    }
}
