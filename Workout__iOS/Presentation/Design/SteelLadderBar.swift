import SwiftUI
import SwiftData

/// Ladder progress as a galvanized steel tube with one collar per step.
/// Done: station-tinted collar with a chalk tick above. Current: station collar with an outline.
/// Pending: plain steel. The rung target shows under each collar.
struct SteelLadderBar: View {
    let steps: [WorkoutStep]
    let currentIndex: Int?
    let station: StationColor

    init(steps: [WorkoutStep], currentIndex: Int?, station: StationColor) {
        self.steps = steps
        self.currentIndex = currentIndex
        self.station = station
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

    private func state(at index: Int) -> RungState {
        if index == currentIndex { return .current }
        return steps[index].isDone ? .done : .pending
    }

    private var accessibilityText: String {
        let doneCount = steps.filter(\.isDone).count
        var text = "Ladder, \(doneCount) of \(steps.count) rungs done"
        if let currentIndex, steps.indices.contains(currentIndex) {
            text += ", current rung \(steps[currentIndex].target) reps"
        }
        return text
    }
}

enum RungState { case done, current, pending }

/// One collar with its tick and number. Each part is its own view so a later task can animate it.
private struct RungColumn: View {
    let target: Int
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
            ChalkTick()
                .stroke(ParkTheme.chalk, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(maxWidth: 28)
                .frame(height: tickHeight)
                .opacity(state == .done ? 1 : 0)
            Collar(state: state, station: station, accent: accent)
                .frame(maxWidth: 18)
                .frame(height: collarHeight)
                .padding(.horizontal, 4)
            Text("\(target)")
                .font(.custom(ParkWeight.bold.fontName, fixedSize: numberSize))
                .monospacedDigit()
                .lineLimit(1)
                // Never below 11 pt when many rungs share a narrow width.
                .minimumScaleFactor(min(1, 11 / numberSize))
                .foregroundStyle(numberColor)
                .padding(.horizontal, 1)
        }
    }

    private var numberColor: Color {
        switch state {
        case .done: return ParkTheme.chalk
        case .current: return currentNumberColor
        case .pending: return Color(hex: 0xA9AEB3)
        }
    }
}

/// A collar clamped on the tube. Metallic shading is material, not text.
private struct Collar: View {
    let state: RungState
    let station: StationColor
    let accent: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        switch state {
        case .pending:
            shape.fill(LinearGradient(
                colors: [Color(hex: 0x5D6368), Color(hex: 0xC7CCD0), Color(hex: 0x6B7177)],
                startPoint: .leading, endPoint: .trailing))
        case .done:
            shape.fill(station.fill)
                .overlay(shape.fill(LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.35), location: 0),
                        .init(color: .white.opacity(0.35), location: 0.45),
                        .init(color: .black.opacity(0.3), location: 1)
                    ],
                    startPoint: .leading, endPoint: .trailing)))
        case .current:
            shape.fill(station.fill)
                .padding(-0.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(accent, lineWidth: 2)
                        .padding(-5)
                )
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(ParkTheme.rubber)
                        .padding(-3.5)
                )
        }
    }
}

/// Galvanized tube: shaded top to bottom.
private struct SteelTube: View {
    var body: some View {
        Rectangle().fill(LinearGradient(
            stops: [
                .init(color: Color(hex: 0x4B5054), location: 0),
                .init(color: Color(hex: 0xB9BEC2), location: 0.28),
                .init(color: Color(hex: 0xF2F4F5), location: 0.4),
                .init(color: Color(hex: 0x9AA0A5), location: 0.68),
                .init(color: Color(hex: 0x3F4448), location: 1)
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
        configurations: ModelConfiguration(isStoredInMemoryOnly: true))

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
        SteelLadderBarPreview(rungs: [], done: 0, station: .lime)
    }
    .padding(.vertical, 24)
    .padding(.horizontal, ParkTheme.margin)
    .background(ParkTheme.rubber)
}
#endif
