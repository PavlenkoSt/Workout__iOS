//
//  WorkoutRubberField.swift
//  Workout__iOS
//

import SwiftUI

/// Lower field of a workout page on rubber ground: title, caption, rest ring,
/// steel ladder, the Log button and the Up next row.
struct WorkoutRubberField: View {
    let card: WorkoutCard
    let station: StationColor
    let nextCard: WorkoutCard?
    let nextStation: StationColor?
    let nextValue: Int?
    let unit: String
    let isCurrent: Bool
    let isLast: Bool
    let bottomInset: CGFloat
    @ObservedObject var timer: RestTimer
    /// The hold on this card; while it runs, the ladder and the Log slab become one Stop slab.
    var hold = HoldTimer()
    let onLog: () -> Void
    var onStartHold: () -> Void = {}
    /// Stop: logs the held seconds, or cancels during get-ready.
    var onStopHold: () -> Void = {}
    let onAdvance: () -> Void
    let onFinish: () -> Void
    let onRestEnd: () -> Void
    /// Bumped by the screen at each rest end; pulses the ring.
    var restPulse: Int = 0

    @Environment(\.workoutCompact) private var isCompact

    private var ringSize: CGFloat { isCompact ? 72 : 100 }
    private var stackSpacing: CGFloat { isCompact ? ParkTheme.grid * 1.25 : ParkTheme.grid * 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: stackSpacing) {
            HStack(alignment: .center, spacing: ParkTheme.grid * 1.5) {
                titleBlock
                    .frame(maxWidth: .infinity, alignment: .leading)
                ringSlot
            }
            VStack(alignment: .leading, spacing: stackSpacing) {
                if card.kind != .session {
                    SteelLadderBar(
                        steps: card.steps,
                        currentIndex: card.steps.firstIndex { !$0.isDone },
                        station: station,
                        unit: unit
                    )
                }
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
    }

    // MARK: Title

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(card.title.uppercased())
                .font(ParkTheme.display(isCompact ? 34 : 44, relativeTo: .largeTitle))
                .foregroundStyle(ParkTheme.chalk)
                .lineLimit(isCompact ? 1 : 2)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(card.title)
                .accessibilityAddTraits(.isHeader)
            if let line = captionLine {
                Text(line)
                    .font(ParkTheme.label(.subheadline, weight: .medium))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .lineLimit(isCompact ? 1 : 2)
            }
        }
    }

    private var captionLine: String? {
        if card.kind == .session {
            return card.summary.isEmpty ? nil : card.summary
        }
        return "\(card.summary) · \(card.doneTotal) of \(card.plannedTotal) \(unit)"
    }

    @ViewBuilder
    private var ringSlot: some View {
        if isCurrent && timer.endsAt != nil {
            RestRing(timer: timer, accent: ringAccent, size: ringSize, onRestEnd: onRestEnd,
                     pulseTrigger: restPulse)
        } else if card.kind != .session {
            // Keeps the title width stable when the ring appears.
            Color.clear.frame(width: ringSize, height: ringSize)
                .accessibilityHidden(true)
        }
    }

    /// Steel-dark is too dim on rubber, so steel stations use plain steel for the arc.
    private var ringAccent: Color { station == .steel ? ParkTheme.steel : station.fill }

    // MARK: Log button

    private var primaryButton: some View {
        Button(action: primaryAction) {
            primaryTitle
                .font(ParkTheme.label(.title3, weight: .bold))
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
        if card.kind == .session { return Text("Mark done") }
        let number = Text("\(nextValue ?? 0)").font(ParkTheme.display(30, relativeTo: .title2))
        return card.kind == .seconds
            ? Text("Start hold · \(number) s")
            : Text("Log set · \(number) reps")
    }

    private var primaryAccessibilityLabel: String {
        if card.isComplete { return isLast ? "Finish workout" : "Next exercise" }
        if card.kind == .session { return "Mark \(card.title) done" }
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
                    Text("Up next: \(Text(upNextName(next)).font(ParkTheme.label(.subheadline, weight: .semibold)).foregroundStyle(ParkTheme.chalk))")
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
            .accessibilityLabel("Up next: \(upNextName(next))")
        } else {
            Color.clear.frame(height: upNextHeight)
                .accessibilityHidden(true)
        }
    }

    private func upNextName(_ next: WorkoutCard) -> String {
        next.kind == .session || next.summary.isEmpty ? next.title : "\(next.title) · \(next.summary)"
    }
}
