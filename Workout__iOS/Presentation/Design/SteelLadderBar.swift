import SwiftUI
import SwiftData
import UIKit

/// Ladder progress as a galvanized steel tube with one collar per step.
/// Done: station-tinted collar with a chalk tick above. Current: station collar with an outline.
/// Pending: plain steel. The rung target shows under each collar.
///
/// Drawn for the dark rubber ground of the workout screen (`ParkTheme.rubber`): chalk ticks, chalk
/// numbers and the rubber gap around the current collar assume that ground. Do not place it on a light surface.
struct SteelLadderBar: View {
    let steps: [WorkoutStep]
    let currentIndex: Int?
    let station: StationColor
    /// Unit for VoiceOver: "reps" or "sec".
    let unit: String
    /// False for straight sets: every collar has the same target, so the numbers add nothing.
    /// The number row keeps its height, so the bar does not change size.
    let showsNumbers: Bool

    init(steps: [WorkoutStep], currentIndex: Int?, station: StationColor, unit: String = "reps",
         showsNumbers: Bool = true) {
        self.steps = steps
        self.currentIndex = currentIndex
        self.station = station
        self.unit = unit
        self.showsNumbers = showsNumbers
    }

    // Proportions from the sketch.
    private let tickHeight: CGFloat = 22
    private let collarHeight: CGFloat = 30
    private let tubeHeight: CGFloat = 14
    private let gap: CGFloat = 4

    var body: some View {
        if !steps.isEmpty {
            HStack(spacing: 0) {
                ForEach(steps.indices, id: \.self) { index in
                    RungColumn(
                        target: steps[index].target,
                        numberMode: numberMode(at: index),
                        state: state(at: index),
                        station: station,
                        tickHeight: tickHeight,
                        collarHeight: collarHeight,
                        gap: gap
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .background(alignment: .top) {
                SteelTube()
                    .frame(height: tubeHeight)
                    .padding(.top, tickHeight + gap + (collarHeight - tubeHeight) / 2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
        }
    }

    /// Above this many steps a number no longer fits under its own collar.
    static let denseStepCount = 25

    /// Whether the number under collar `index` shows. Up to `denseStepCount` steps every number
    /// shows. Above that, every other number shows, and the first, current and last always show;
    /// a number next to one of those hides, so no two shown numbers are neighbours and each
    /// can use the empty space of its neighbours.
    static func showsNumber(at index: Int, count: Int, currentIndex: Int?) -> Bool {
        guard count > denseStepCount else { return true }
        let anchors = Set([0, count - 1] + (currentIndex.map { [$0] } ?? []))
        if anchors.contains(index) { return true }
        if anchors.contains(index - 1) || anchors.contains(index + 1) { return false }
        return index.isMultiple(of: 2)
    }

    private func numberMode(at index: Int) -> RungNumberMode {
        guard showsNumbers else { return .hidden }
        guard steps.count > Self.denseStepCount else { return .fitted }
        return Self.showsNumber(at: index, count: steps.count, currentIndex: currentIndex)
            ? .overflowing : .hidden
    }

    private func state(at index: Int) -> RungState {
        if index == currentIndex { return .current }
        return steps[index].isDone ? .done : .pending
    }

    var accessibilityText: String {
        let doneCount = steps.filter(\.isDone).count
        var text = "Ladder, \(doneCount) of \(steps.count) rungs done"
        if let currentIndex, steps.indices.contains(currentIndex) {
            text += ", current rung \(steps[currentIndex].target) \(unit)"
        }
        return text
    }
}

enum RungState { case done, current, pending }

/// How a rung number lays out: inside its column (scaled to fit), across its empty neighbours
/// (dense ladders), or not at all.
enum RungNumberMode { case fitted, overflowing, hidden }

/// Collar width and current-outline inset for one column, so the outline never reaches a neighbour.
struct CollarMetrics: Equatable {
    static let maxCollarWidth: CGFloat = 18
    static let minCollarWidth: CGFloat = 4
    static let maxRingInset: CGFloat = 5
    /// Clear space kept between the outline and the column edge.
    static let edgeClearance: CGFloat = 1

    let collarWidth: CGFloat
    let ringInset: CGFloat

    init(columnWidth: CGFloat) {
        let room = max(columnWidth - 2 * (Self.maxRingInset + Self.edgeClearance), Self.minCollarWidth)
        collarWidth = min(Self.maxCollarWidth, room)
        let spare = (columnWidth - collarWidth) / 2 - Self.edgeClearance
        ringInset = max(min(Self.maxRingInset, spare), 0)
    }
}

/// Non-theme colours of the steel material and the pending number. All are drawn on rubber
/// and are taken from the sketch (.impeccable/mocks/decision2/model-pick.html). Metal shading is
/// material, not text, so these gradients do not need text contrast.
private enum LadderPalette {
    static let pendingNumber = Color(hex: 0xA9AEB3)          // dark-ground secondary text
    static let collarShadow = Color(hex: 0x5D6368)
    static let collarHighlight = Color(hex: 0xC7CCD0)
    static let collarShadowRight = Color(hex: 0x6B7177)
    static let tubeTop = Color(hex: 0x4B5054)
    static let tubeUpper = Color(hex: 0xB9BEC2)
    static let tubeHighlight = Color(hex: 0xF2F4F5)
    static let tubeLower = Color(hex: 0x9AA0A5)
    static let tubeBottom = Color(hex: 0x3F4448)
}

/// One collar with its tick and number. Each part is its own view so it can animate on its own.
private struct RungColumn: View {
    let target: Int
    let numberMode: RungNumberMode
    let state: RungState
    let station: StationColor
    let tickHeight: CGFloat
    let collarHeight: CGFloat
    let gap: CGFloat

    @ScaledMetric(relativeTo: .subheadline) private var numberSize: CGFloat = 15

    /// Outline of the current collar. Steel-dark does not show on rubber, so steel uses chalk.
    private var accent: Color { station == .steel ? ParkTheme.chalk : station.fill }

    /// Green and steel-dark text on rubber is below 4.5:1, so those stations use chalk numbers.
    private var currentNumberColor: Color {
        switch station {
        case .lime, .orange: return station.fill
        case .green, .steel: return ParkTheme.chalk
        }
    }

    var body: some View {
        VStack(spacing: gap) {
            // Draws on when the rung's set is logged; fades out on undo.
            ChalkDrawOn(shape: ChalkTick(), isDrawn: state == .done, color: ParkTheme.chalk,
                        style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(maxWidth: 28)
                .frame(height: tickHeight)
            GeometryReader { geo in
                let metrics = CollarMetrics(columnWidth: geo.size.width)
                Collar(state: state, station: station, accent: accent, ringInset: metrics.ringInset)
                    .frame(width: metrics.collarWidth, height: collarHeight)
                    .frame(maxWidth: .infinity)
            }
            .frame(height: collarHeight)
            number
        }
    }

    @ViewBuilder
    private var number: some View {
        let font = Font.custom(ParkWeight.bold.fontName, fixedSize: numberSize)
        switch numberMode {
        case .fitted:
            Text("\(target)")
                .font(font)
                .monospacedDigit()
                .lineLimit(1)
                // Never below 11 pt when many rungs share a narrow width.
                .minimumScaleFactor(min(1, 11 / numberSize))
                .foregroundStyle(numberColor)
                .padding(.horizontal, 1)
        case .overflowing, .hidden:
            // An empty line keeps the row height; the number draws in an overlay, so it may
            // spread over the empty columns beside it without widening this one.
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: UIFont(name: ParkWeight.bold.fontName, size: numberSize)?.lineHeight
                       ?? numberSize * 1.2)
                .overlay {
                    if numberMode == .overflowing {
                        Text("\(target)")
                            .font(.custom(ParkWeight.bold.fontName, fixedSize: min(numberSize, 13)))
                            .monospacedDigit()
                            .fixedSize()
                            .foregroundStyle(numberColor)
                    }
                }
        }
    }

    private var numberColor: Color {
        switch state {
        case .done: return ParkTheme.chalk
        case .current: return currentNumberColor
        case .pending: return LadderPalette.pendingNumber
        }
    }
}

/// A collar clamped on the tube. Metallic shading is material, not text.
/// All states share one layer stack, so a state change animates the layers in place:
/// the station fill springs up from the bottom when the rung becomes current, the shading
/// fades in when it is done. Under Reduce Motion the layers only cross-fade.
private struct Collar: View {
    let state: RungState
    let station: StationColor
    let accent: Color
    /// Distance from the collar to the outside of the current outline.
    let ringInset: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFilled: Bool { state != .pending }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let outline = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(
                colors: [LadderPalette.collarShadow, LadderPalette.collarHighlight, LadderPalette.collarShadowRight],
                startPoint: .leading, endPoint: .trailing))
            shape.fill(station.fill)
                .padding(state == .current ? -0.5 : 0)
                .scaleEffect(x: 1, y: isFilled || reduceMotion ? 1 : 0.001, anchor: .bottom)
                .opacity(isFilled || !reduceMotion ? 1 : 0)
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.35), location: 0),
                    .init(color: .white.opacity(0.35), location: 0.45),
                    .init(color: .black.opacity(0.3), location: 1)
                ],
                startPoint: .leading, endPoint: .trailing))
                .opacity(state == .done ? 1 : 0)
        }
        .overlay(
            outline
                .strokeBorder(accent, lineWidth: min(2, ringInset))
                .padding(-ringInset)
                .opacity(state == .current ? 1 : 0)
        )
        .background(
            outline
                .fill(ParkTheme.rubber)
                .padding(-ringInset * 0.7)
                .opacity(state == .current ? 1 : 0)
        )
        .animation(reduceMotion ? ParkMotion.reducedFade : ParkMotion.collarFill, value: state)
    }
}

/// Galvanized tube: shaded top to bottom.
private struct SteelTube: View {
    var body: some View {
        Rectangle().fill(LinearGradient(
            stops: [
                .init(color: LadderPalette.tubeTop, location: 0),
                .init(color: LadderPalette.tubeUpper, location: 0.28),
                .init(color: LadderPalette.tubeHighlight, location: 0.4),
                .init(color: LadderPalette.tubeLower, location: 0.68),
                .init(color: LadderPalette.tubeBottom, location: 1)
            ],
            startPoint: .top, endPoint: .bottom))
    }
}

/// Chalk tick (check mark) drawn in a 28 x 22 box, as in the sketch.
struct ChalkTick: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 28, sy = rect.height / 22
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(3, 12.5))
        path.addCurve(to: p(9.6, 19.4), control1: p(5.4, 14.2), control2: p(7.6, 16.8))
        path.addCurve(to: p(25, 2.2), control1: p(13.4, 12.2), control2: p(18.6, 6.4))
        return path
    }
}

#if DEBUG
private struct SteelLadderBarPreview: View {
    let rungs: [Int]
    let done: Int
    let station: StationColor
    @State private var container = try? ModelContainer(
        for: TrainingDay.self, TrainingExercise.self, SetLog.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))

    var body: some View {
        let day = TrainingDay(date: .now)
        let steps = rungs.enumerated().map { i, reps in
            WorkoutStep(
                exercise: TrainingExercise(name: "Pull-ups", sets: 1, reps: reps, rest: 60,
                                           trainingDay: day, type: .ladder),
                target: reps,
                isDone: i < done)
        }
        SteelLadderBar(steps: steps, currentIndex: done < rungs.count ? done : nil, station: station)
    }
}

#Preview("Steel ladder") {
    VStack(spacing: 32) {
        SteelLadderBarPreview(rungs: [1, 2, 3, 4, 5], done: 3, station: .lime)
        SteelLadderBarPreview(rungs: [1, 2, 3, 4, 5], done: 1, station: .orange)
        SteelLadderBarPreview(rungs: Array(1...12), done: 7, station: .green)
        SteelLadderBarPreview(rungs: Array(10...39), done: 13, station: .orange)
        SteelLadderBarPreview(rungs: [], done: 0, station: .lime)
    }
    .padding(.vertical, 24)
    .padding(.horizontal, ParkTheme.margin)
    .background(ParkTheme.rubber)
}
#endif
