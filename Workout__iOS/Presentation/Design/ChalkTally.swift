import SwiftUI

/// Chalk tally marks: one hand-drawn vertical stroke per set, in groups of five. Done strokes
/// are solid in the tally colour; pending strokes are steel at 30% opacity. A group gets its
/// diagonal strike only when all five of its strokes are done.
/// Jitter is seeded by stroke index, so the marks never change between redraws.
/// At most `maxStrokes` strokes draw; a longer plan adds a "+n" label for the rest, so the
/// tally never grows wider than two groups and a label.
struct ChalkTally: View {
    static let maxStrokes = 10

    let done: Int
    let total: Int
    let color: Color
    let height: CGFloat

    init(done: Int, total: Int, color: Color, height: CGFloat = 22) {
        self.total = max(total, 0)
        self.done = min(max(done, 0), max(total, 0))
        self.color = color
        self.height = height
    }

    // Proportions from the sketch: 22 pt tall strokes, 9 pt apart, 2.4 pt line.
    private var pitch: CGFloat { height * 9 / 22 }
    private var lineWidth: CGFloat { height * 2.4 / 22 }
    private var groupGap: CGFloat { height * 6 / 22 }
    /// Distance from the first stroke of a group to the first stroke of the next group.
    private var groupWidth: CGFloat { pitch * 5 + groupGap }

    /// Stroke slots drawn: the plan, capped at `maxStrokes`.
    var strokeCount: Int { min(total, Self.maxStrokes) }
    /// Sets beyond the drawn slots, shown as "+n".
    var overflow: Int { max(total - Self.maxStrokes, 0) }

    /// Width of the drawn strokes (without the "+n" label).
    var strokesWidth: CGFloat {
        let count = strokeCount
        guard count > 0 else { return 0 }
        let fullGroups = (count - 1) / 5
        let inLastGroup = count - fullGroups * 5
        return CGFloat(fullGroups) * groupWidth + CGFloat(inLastGroup - 1) * pitch + pitch * 0.7
    }

    var body: some View {
        HStack(spacing: groupGap) {
            ZStack(alignment: .topLeading) {
                ForEach(0..<strokeCount, id: \.self) { index in
                    // A newly done stroke draws on over its faint steel guide; an undone one fades out.
                    ChalkDrawOn(shape: ChalkStroke(geometry: geometry(for: index), seed: UInt64(index)),
                                isDrawn: index < done, color: color, style: strokeStyle,
                                restingOpacity: 0.3, restingColor: ParkTheme.steel)
                }
                ForEach(0..<(strokeCount / 5), id: \.self) { group in
                    // The strike has no guide: it appears only when its group is complete.
                    ChalkDrawOn(shape: ChalkStroke(geometry: strikeGeometry(for: group),
                                                   seed: UInt64(1000 + group)),
                                isDrawn: isStruck(group: group), color: color, style: strokeStyle)
                }
            }
            .frame(width: strokesWidth, height: total > 0 ? height : 0, alignment: .topLeading)

            if overflow > 0 {
                Text("+\(overflow)")
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    var accessibilityText: String { "\(done) of \(total) sets" }

    /// True when group `group` has five drawn strokes and all five are done.
    func isStruck(group: Int) -> Bool {
        let end = (group + 1) * 5
        return group >= 0 && end <= strokeCount && end <= done
    }

    /// Start and end of stroke `index`, in points inside the tally frame.
    private func geometry(for index: Int) -> (CGPoint, CGPoint) {
        let group = index / 5
        let slot = index % 5
        let x = CGFloat(group) * groupWidth + pitch * 0.35 + CGFloat(slot) * pitch
        return (CGPoint(x: x, y: height * 0.05), CGPoint(x: x, y: height * 0.95))
    }

    /// Diagonal strike from lower left to upper right across the five strokes of `group`.
    private func strikeGeometry(for group: Int) -> (CGPoint, CGPoint) {
        let originX = CGFloat(group) * groupWidth
        return (CGPoint(x: originX, y: height * 0.8),
                CGPoint(x: originX + pitch * 4.7, y: height * 0.2))
    }

    /// Solid round stroke. Dash breaks were tried and read as a dotted line, not chalk;
    /// the hand-drawn look comes from the seeded wobble and tilt in `ChalkStroke`.
    private var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
    }
}

/// One chalk stroke as its own shape, so `ChalkDrawOn` can animate `trim` per stroke.
struct ChalkStroke: Shape {
    let geometry: (CGPoint, CGPoint)
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        var rng = SplitMix64(seed: seed &* 0x9E37 &+ 17)
        func jitter(_ amount: CGFloat) -> CGFloat { (CGFloat(rng.nextUnit()) * 2 - 1) * amount }

        let (start, end) = geometry
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else { return Path() }
        // Unit normal to the stroke, for the wobble.
        let normal = CGPoint(x: -(end.y - start.y) / length, y: (end.x - start.x) / length)
        let wobble = length * 0.06
        let tilt = jitter(length * 0.05)

        let p0 = CGPoint(x: start.x + rect.minX + jitter(length * 0.03) - tilt * 0.5,
                         y: start.y + rect.minY + jitter(length * 0.03))
        let p3 = CGPoint(x: end.x + rect.minX + jitter(length * 0.03) + tilt * 0.5,
                         y: end.y + rect.minY + jitter(length * 0.03))
        func point(at t: CGFloat, offset: CGFloat) -> CGPoint {
            CGPoint(x: p0.x + (p3.x - p0.x) * t + normal.x * offset,
                    y: p0.y + (p3.y - p0.y) * t + normal.y * offset)
        }
        var path = Path()
        path.move(to: p0)
        path.addCurve(to: p3,
                      control1: point(at: 0.33, offset: jitter(wobble)),
                      control2: point(at: 0.66, offset: jitter(wobble)))
        return path
    }
}

#Preview("Chalk tallies") {
    VStack(alignment: .leading, spacing: 16) {
        ForEach([0, 3, 5, 7], id: \.self) { done in
            HStack(spacing: 16) {
                ChalkTally(done: done, total: 7, color: ParkTheme.text)
                Text("\(done) of 7")
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
        }
        ChalkTally(done: 9, total: 12, color: ParkTheme.chalk, height: 32)
            .padding(8)
            .background(ParkTheme.rubber)
        ChalkTally(done: 14, total: 30, color: ParkTheme.chalk)
            .padding(8)
            .background(ParkTheme.rubber)
    }
    .padding(ParkTheme.margin)
    .background(ParkTheme.surface)
}
