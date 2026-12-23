import SwiftUI

/// Fill of a program card. Each program has its own colour, so a card is easy to find again.
enum ProgramCardColor {
    case lime, orange, ink, green

    static func of(programID: String) -> ProgramCardColor {
        switch programID {
        case "first-pull-up", "hand-balance-basics": return .lime
        case "push-up-builder": return .orange
        case "dips-parallel-bars": return .green
        default: return .ink
        }
    }

    var fill: Color {
        switch self {
        case .lime: return ParkTheme.lime
        case .orange: return ParkTheme.orange
        case .ink: return ParkTheme.ink
        case .green: return ParkTheme.parkGreen
        }
    }

    /// Ink on lime and orange, chalk on ink and green (as `StationColor.onFill`).
    var onFill: Color {
        switch self {
        case .lime, .orange: return ParkTheme.ink
        case .ink, .green: return ParkTheme.chalk
        }
    }

    /// An ink card on the dark ground needs an edge.
    var hasRule: Bool { self == .ink }
}

/// One program in the Plans carousel: "<Equipment> · <Level>", the name in Anton,
/// "<weeks> weeks · <days> days a week" and a Pro chip when the program is locked.
struct ProgramCard: View {
    let program: Program
    let isLocked: Bool

    static let width: CGFloat = 200
    static let height: CGFloat = 150
    static let largeTextWidth: CGFloat = 280
    private static let corner: CGFloat = 20

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var color: ProgramCardColor { .of(programID: program.id) }
    /// Large text: lines wrap instead of cutting words, and the card grows in height.
    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PlansSections.programLabel(program).uppercased())
                .font(ParkTheme.label(.caption2, weight: .bold))
                .tracking(0.3)
                .foregroundStyle(color.onFill.opacity(0.75))
                .lineLimit(isLargeText ? 3 : 1)
                .fixedSize(horizontal: false, vertical: true)

            Text(program.name.uppercased())
                .font(ParkTheme.display(24, relativeTo: .title2))
                .foregroundStyle(color.onFill)
                .lineLimit(isLargeText ? 4 : 2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: ParkTheme.grid)

            let layout = isLargeText
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 6))
            layout {
                Text(PlansSections.programLength(program))
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(color.onFill)
                    .lineLimit(isLargeText ? 4 : 1)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: isLargeText)
                if !isLargeText {
                    Spacer(minLength: 0)
                }
                if isLocked {
                    ProChip(isCompact: true)
                        .fixedSize()
                }
            }
        }
        .padding(14)
        // Large text: a wider card, so words do not break inside.
        .frame(width: isLargeText ? Self.largeTextWidth : Self.width, alignment: .leading)
        .frame(minHeight: Self.height, alignment: .topLeading)
        .background(color.fill, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .overlay {
            if color.hasRule {
                RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                    .strokeBorder(ParkTheme.rule, lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
        // A card in a carousel cannot grow without limit: text stops at the second
        // accessibility size, which still fits the widest program name.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var accessibilityText: String {
        let parts = [program.name, PlansSections.programLabel(program), PlansSections.programLength(program)]
            + (isLocked ? ["Pro"] : [])
        return parts.joined(separator: ", ")
    }
}

#Preview("Program cards") {
    ScrollView(.horizontal) {
        HStack(spacing: 12) {
            ForEach(ProgramCatalog.programs) { program in
                ProgramCard(program: program, isLocked: !program.isFree)
            }
        }
        .padding()
    }
    .background(ParkTheme.ground)
}
