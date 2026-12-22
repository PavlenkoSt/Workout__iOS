import SwiftData
import SwiftUI

/// The one authored motion set of the Street Park world. Under Reduce Motion every move
/// becomes a short opacity cross-fade (or nothing): no trim, no spring, no scale.
enum ParkMotion {
    /// A chalk stroke or tick draws on when its set is logged.
    static let drawOn = Animation.easeOut(duration: 0.35)
    /// A ladder collar fills when its rung becomes current or done.
    static let collarFill = Animation.spring(duration: 0.25)
    /// The last stroke fades out on undo.
    static let undoFade = Animation.easeOut(duration: 0.2)
    /// The only motion left under Reduce Motion.
    static let reducedFade = Animation.easeOut(duration: 0.15)
    /// Rest ring pulse at zero: scale 1 → 1.08 → 1 over 0.5 s.
    static let pulseScale: CGFloat = 1.08
    static let pulseHalf: TimeInterval = 0.25
}

/// A chalk mark that draws on (`trim` 0 → 1) when `isDrawn` turns true and fades out when it
/// turns false. The motion follows the data, not a tap: a mark that is already drawn when the
/// view appears shows at once. Under the drawn mark the full shape rests at `restingOpacity`
/// (0 hides it), so a pending tally stroke stays visible as a faint guide.
struct ChalkDrawOn<S: Shape>: View {
    let shape: S
    let isDrawn: Bool
    let color: Color
    let style: StrokeStyle
    var restingOpacity: Double = 0
    /// Colour of the faint guide; nil uses `color`.
    var restingColor: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat
    @State private var visible: Double

    init(shape: S, isDrawn: Bool, color: Color, style: StrokeStyle, restingOpacity: Double = 0,
         restingColor: Color? = nil) {
        self.shape = shape
        self.restingColor = restingColor
        self.isDrawn = isDrawn
        self.color = color
        self.style = style
        self.restingOpacity = restingOpacity
        _drawn = State(initialValue: isDrawn ? 1 : 0)
        _visible = State(initialValue: isDrawn ? 1 : 0)
    }

    var body: some View {
        ZStack {
            if restingOpacity > 0 {
                shape.stroke(restingColor ?? color, style: style).opacity(restingOpacity)
            }
            shape.trim(from: 0, to: drawn)
                .stroke(color, style: style)
                .opacity(visible)
        }
        .onChange(of: isDrawn) { _, nowDrawn in
            nowDrawn ? drawOn() : fadeOut()
        }
    }

    private func drawOn() {
        if reduceMotion {
            drawn = 1
            withAnimation(ParkMotion.reducedFade) { visible = 1 }
        } else {
            // `drawn` is 0 here (initial value or reset after the last fade-out), except
            // when the set is logged again during an undo fade: then the mark just shows.
            visible = 1
            withAnimation(ParkMotion.drawOn) { drawn = 1 }
        }
    }

    private func fadeOut() {
        withAnimation(reduceMotion ? ParkMotion.reducedFade : ParkMotion.undoFade) {
            visible = 0
        } completion: {
            // Ready to draw on again. A set logged again during the fade made the mark
            // visible; keep it drawn then.
            if visible == 0 { drawn = 0 }
        }
    }
}

#if DEBUG
/// Drives the motion set by hand: Log draws the next tick and stroke and fills the next collar,
/// Undo fades the last one, Rest end pulses the ring.
private struct ParkMotionPreview: View {
    @State private var done = 2
    @State private var pulse = 0
    /// Keeps the SwiftData schema alive for the unsaved exercises below.
    @State private var container = WorkoutPreviewData.container()
    @State private var timer: RestTimer = {
        let suite = "preview.parkMotion"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let timer = RestTimer(defaults: defaults, notifier: PreviewRestNotifier(),
                              now: { Date().addingTimeInterval(-200) })
        timer.start(seconds: 120, exerciseName: "Preview")
        return timer
    }()
    private let rungs = [1, 2, 3, 4, 5]

    var body: some View {
        let day = TrainingDay(date: .now)
        let steps = rungs.enumerated().map { i, reps in
            WorkoutStep(
                exercise: TrainingExercise(name: "Pull-ups", sets: 1, reps: reps, rest: 60,
                                           trainingDay: day, type: .ladder),
                target: reps,
                isDone: i < done)
        }
        VStack(spacing: 28) {
            HStack {
                ChalkTally(done: done, total: rungs.count, color: ParkTheme.chalk, height: 32)
                Spacer()
                RestCountdownField(timer: timer, ink: ParkTheme.chalk, size: CGSize(width: 160, height: 100),
                              cap: 80, pulseTrigger: pulse)
            }
            SteelLadderBar(steps: steps, currentIndex: done < rungs.count ? done : nil, station: .lime)
            HStack(spacing: 12) {
                Button("Undo") { done = max(done - 1, 0) }
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .contentShape(Rectangle())
                    .foregroundStyle(ParkTheme.chalk)
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ParkTheme.chalk.opacity(0.3)))
                Button("Log") { done = min(done + 1, rungs.count) }
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .contentShape(Rectangle())
                    .foregroundStyle(ParkTheme.ink)
                    .background(ParkTheme.lime, in: RoundedRectangle(cornerRadius: 18))
                    .sensoryFeedback(.impact(weight: .medium), trigger: done) { old, new in new > old }
            }
            .font(ParkTheme.label(.title3, weight: .bold))
            Button("Rest end") { pulse += 1 }
                .font(ParkTheme.label(.subheadline, weight: .semibold))
                .foregroundStyle(ParkTheme.chalk)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .padding(ParkTheme.margin)
        .frame(maxHeight: .infinity)
        .background(ParkTheme.rubber)
    }
}

#Preview("Workout motion") {
    ParkMotionPreview()
}
#endif
