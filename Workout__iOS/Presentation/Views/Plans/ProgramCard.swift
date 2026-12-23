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
    private static let corner: CGFloat = 20

    private var color: ProgramCardColor { .of(programID: program.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PlansSections.programLabel(program).uppercased())
                .font(ParkTheme.label(.caption2, weight: .bold))
                .tracking(0.3)
                .foregroundStyle(color.onFill.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(program.name.uppercased())
                .font(ParkTheme.display(24, relativeTo: .title2))
                .foregroundStyle(color.onFill)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: ParkTheme.grid)

            HStack(alignment: .center, spacing: 6) {
                Text(PlansSections.programLength(program))
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(color.onFill)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if isLocked {
                    ProChip(isCompact: true)
                        .fixedSize()
                }
            }
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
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
