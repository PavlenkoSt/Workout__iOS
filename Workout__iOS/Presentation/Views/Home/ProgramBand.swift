import SwiftUI

/// The program band on Today, above the day header: an ink slab with the week in a lime badge
/// (a check when complete), the title over the subtitle, a thin progress bar and a chevron.
/// A tap opens the program.
struct ProgramBand: View {
    let model: ProgramBandModel
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private static let corner: CGFloat = 16
    private static let chalkDim = Color(hex: 0xA9AEB3)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                badge

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.title)
                        .font(ParkTheme.label(.subheadline, weight: .bold))
                        .foregroundStyle(ParkTheme.chalk)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Text(model.subtitle)
                        .font(ParkTheme.label(.footnote, weight: .medium))
                        .foregroundStyle(Self.chalkDim)
                        .lineLimit(2)
                    progressBar
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Self.chalkDim)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .background(ParkTheme.ink, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .overlay {
                // Ink on the rubber ground of dark mode needs an edge.
                if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                        .strokeBorder(ParkTheme.chalk.opacity(0.14), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityValue(model.accessibilityValue)
        .accessibilityHint("Opens the program")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("program_band")
        // The badge and the bar are fixed shapes; the text wraps up to here.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var badge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ParkTheme.lime)
            if model.isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(ParkTheme.ink)
            } else {
                Text("\(model.week)")
                    .font(ParkTheme.display(24, relativeTo: .title3))
                    .foregroundStyle(ParkTheme.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
        .frame(width: 40, height: 40)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(ParkTheme.chalk.opacity(0.18))
                Capsule().fill(ParkTheme.lime)
                    .frame(width: max(proxy.size.width * model.progress, model.progress > 0 ? 4 : 0))
            }
        }
        .frame(height: 4)
    }
}

/// Today with nothing planned and no program: a short pitch, the first program, "See all
/// programs" and "Plan my own day" (the add-exercise action of an empty day).
struct EmptyDayProgramOffer: View {
    let program: Program
    let onOpenProgram: () -> Void
    let onSeeAllPrograms: () -> Void
    let onPlanOwnDay: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private static let corner: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("NOTHING PLANNED TODAY")
                .font(ParkTheme.display(28, relativeTo: .title))
                .foregroundStyle(ParkTheme.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Nothing planned today")
                .accessibilityAddTraits(.isHeader)

            Text("Pick a program and the app plans your weeks. Or start one workout now.")
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            programCard
                .padding(.top, 4)

            PlanPrimaryButton(title: "See all programs", action: onSeeAllPrograms)
                .accessibilityIdentifier("empty_see_all_programs")
            PlanSecondaryButton(title: "Plan my own day", action: onPlanOwnDay)
                .accessibilityIdentifier("empty_plan_own_day")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .overlay {
            if colorScheme == .dark {
                RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                    .strokeBorder(ParkTheme.rule, lineWidth: 1)
            }
        }
    }

    private var programLabel: String {
        "\(PlansSections.programLabel(program)) · \(program.weeks == 1 ? "1 week" : "\(program.weeks) weeks")"
    }

    private var programCard: some View {
        let color = ProgramCardColor.of(programID: program.id)
        return Button(action: onOpenProgram) {
            VStack(alignment: .leading, spacing: 4) {
                Text(programLabel.uppercased())
                    .font(ParkTheme.label(.caption2, weight: .bold))
                    .tracking(0.3)
                    .foregroundStyle(color.onFill.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                Text(program.name.uppercased())
                    .font(ParkTheme.display(26, relativeTo: .title2))
                    .foregroundStyle(color.onFill)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: ParkTheme.margin)
                Text("Recommended to start")
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(color.onFill)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(color.fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(program.name), \(programLabel), recommended to start")
        .accessibilityHint("Opens the program")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("empty_program_card")
    }
}

#Preview("Program band") {
    let program = ProgramCatalog.program(id: "first-pull-up")!
    let enrollment = ProgramEnrollment(programID: program.id, startDate: Date(), weekdays: [1, 3, 5])
    let status = ProgramStatus(program: program, enrollment: enrollment, doneSessions: [0, 1, 2, 3], nextSession: 4)
    VStack(spacing: 16) {
        ProgramBand(model: ProgramBandModel.make(status: status)!) {}
        ProgramBand(model: ProgramBandModel.make(status: ProgramStatus(
            program: program, enrollment: enrollment, doneSessions: Set(0..<18), nextSession: nil))!) {}
        EmptyDayProgramOffer(program: program, onOpenProgram: {}, onSeeAllPrograms: {}, onPlanOwnDay: {})
    }
    .padding()
    .background(ParkTheme.ground)
}
