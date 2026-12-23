import SwiftUI
import Toasts

/// A program: the coloured hero, its week blocks, the footnote and "Start program"
/// ("Unlock with Pro" when locked). The Today band opens it in `.active` mode, with the pause,
/// move days and stop controls, or "Pick the next one" when the program is complete.
struct ProgramScreen: View {
    enum Mode {
        /// Opened from Plans: the bottom button starts the program.
        case browse
        /// Opened from the Today band for the shown enrollment.
        case active(ProgramEnrollment)
    }

    let program: Program
    let mode: Mode
    @ObservedObject var programService: ProgramService
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    /// After a successful start: the caller closes Plans and shows today.
    var onStarted: () -> Void = {}
    /// `.active` only: after "Stop program" or dismissing "Program complete". The caller closes the screen.
    var onEnded: () -> Void = {}
    /// `.active` only: "Pick the next one". The caller shows Plans.
    var onPickNext: () -> Void = {}

    @Environment(\.presentToast) private var presentToast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var expandedBlocks: Set<Int> = []
    @State private var replaceQuestion: String?
    @State private var isShowingDays = false
    @State private var daysSheetHeight: CGFloat = 0
    /// `.active` only: the status of the enrollment, read on appear and after each action.
    @State private var activeStatus: ProgramStatus?
    @State private var isShowingMoveDays = false
    @State private var moveSheetHeight: CGFloat = 0
    @State private var isConfirmingStop = false

    private var color: ProgramCardColor { .of(programID: program.id) }

    /// While entitlements load nothing shows as locked, so a Pro user never sees the lock flash.
    private var isLocked: Bool {
        !monetizationState.isLoading && PlansSections.isLocked(isFree: program.isFree, isPro: monetizationState.isPro)
    }

    /// A Pro program cannot start before the entitlements are known.
    private var isWaitingForEntitlements: Bool {
        monetizationState.isLoading && !program.isFree
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ParkTheme.margin) {
                PlanHero(
                    fill: color.fill, onFill: color.onFill, hasDarkText: color == .lime || color == .orange,
                    hasRule: color.hasRule,
                    chips: program.equipment.map(\.title) + [
                        program.level.title,
                        program.weeks == 1 ? "1 week" : "\(program.weeks) weeks",
                        program.daysPerWeek == 1 ? "1 day a week" : "\(program.daysPerWeek) days a week",
                    ],
                    name: program.name,
                    summary: program.summary
                )

                PlansSectionTitle(title: "Weeks") { EmptyView() }

                weeks

                Text("The app increases the numbers when you complete a week. You can edit each day as usual.")
                    .font(ParkTheme.label(.footnote))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, ParkTheme.margin)
            .padding(.top, ParkTheme.grid)
            .padding(.bottom, ParkTheme.margin * 2)
            .frame(maxWidth: ParkTheme.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { bottomArea }
        .background {
            SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck, density: 0.06)
                .drawingGroup()
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $isShowingDays) {
            ProgramDaysSheet(
                program: program,
                preview: { try programService.preview(program, weekdays: $0) },
                onConfirm: start
            )
            .presentationDragIndicator(.visible)
            .parkSheetDetent($daysSheetHeight)
        }
        .task { refreshActive() }
    }

    // MARK: - Weeks

    private var weeks: some View {
        VStack(spacing: 0) {
            ForEach(Array(program.blocks.enumerated()), id: \.offset) { index, block in
                if index > 0 {
                    Rectangle().fill(ParkTheme.rule).frame(height: 1)
                }
                WeekBlockRow(
                    block: block,
                    isExpanded: expandedBlocks.contains(index),
                    toggle: {
                        withAnimation(reduceMotion ? ParkMotion.reducedFade : .snappy(duration: 0.25)) {
                            if expandedBlocks.contains(index) {
                                expandedBlocks.remove(index)
                            } else {
                                expandedBlocks.insert(index)
                            }
                        }
                    }
                )
            }
        }
        .padding(.horizontal, ParkTheme.margin)
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Bottom

    @ViewBuilder
    private var bottomArea: some View {
        switch mode {
        case .browse:
            PlanBottomBar {
                if isLocked {
                    PlanPrimaryButton(title: "Unlock with Pro", systemImage: "lock.fill", action: presentPaywall)
                        .accessibilityIdentifier("program_unlock")
                } else {
                    PlanPrimaryButton(title: "Start program", systemImage: "play.fill", action: startTapped)
                        .disabled(isWaitingForEntitlements)
                        .opacity(isWaitingForEntitlements ? 0.5 : 1)
                        .accessibilityIdentifier("program_start")
                        // On the button, so the dialog points at what the user tapped.
                        .confirmationDialog(
                            replaceQuestion ?? "",
                            isPresented: Binding(get: { replaceQuestion != nil },
                                                 set: { if !$0 { replaceQuestion = nil } }),
                            titleVisibility: .visible
                        ) {
                            Button("Start program") { isShowingDays = true }
                            Button("Cancel", role: .cancel) {}
                        }
                }
            }
        case .active(let enrollment):
            if let status = activeStatus {
                activeControls(enrollment: enrollment, status: status)
            }
        }
    }

    /// Complete: "Pick the next one" and "Done" (dismisses "Program complete"). Else pause or
    /// resume, "Move days" and the destructive "Stop program".
    @ViewBuilder
    private func activeControls(enrollment: ProgramEnrollment, status: ProgramStatus) -> some View {
        PlanBottomBar {
            if status.isComplete {
                Text("Program complete")
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                // Plans only: the band stays until "Done" or the next start.
                PlanPrimaryButton(title: "Pick the next one", systemImage: "arrow.right", action: onPickNext)
                .accessibilityIdentifier("program_pick_next")
                PlanSecondaryButton(title: "Done") {
                    if act("Could not close the program", { try programService.dismissCompletion(enrollment) }) {
                        onEnded()
                    }
                }
                .accessibilityIdentifier("program_done")
            } else {
                if enrollment.isPaused {
                    PlanPrimaryButton(title: "Resume program", systemImage: "play.fill") {
                        act("Could not resume the program") { try programService.resume(enrollment) }
                    }
                    .accessibilityIdentifier("program_resume")
                } else {
                    PlanPrimaryButton(title: "Pause program", systemImage: "pause.fill") {
                        act("Could not pause the program") { try programService.pause(enrollment) }
                    }
                    .accessibilityIdentifier("program_pause")
                }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    PlanSecondaryButton(title: "Move days") { isShowingMoveDays = true }
                        .accessibilityIdentifier("program_move_days")
                    Button(role: .destructive) { isConfirmingStop = true } label: {
                        Text("Stop program")
                            .font(ParkTheme.label(.headline, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(ParkTheme.rule, lineWidth: 1.5))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("program_stop")
                    .confirmationDialog(
                        "Stop \(program.name)?",
                        isPresented: $isConfirmingStop,
                        titleVisibility: .visible
                    ) {
                        Button("Stop program", role: .destructive) {
                            if act("Could not stop the program", { try programService.stop(enrollment) }) {
                                onEnded()
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Past workouts and logged sets stay. Future workouts of this program are removed.")
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingMoveDays) {
            ProgramDaysSheet(
                program: program,
                initialWeekdays: enrollment.weekdays,
                preview: { movePreview(weekdays: $0, status: status) },
                confirmTitle: { _ in "Move days" },
                confirmFailure: "Could not move the days. Try again.",
                onConfirm: { weekdays in
                    try programService.moveDays(enrollment, to: weekdays)
                    isShowingMoveDays = false
                    refreshActive()
                }
            )
            .presentationDragIndicator(.visible)
            .parkSheetDetent($moveSheetHeight)
        }
    }

    // MARK: - Actions

    /// Reads the status of the `.active` enrollment. A read failure keeps the last status.
    private func refreshActive() {
        guard case .active(let enrollment) = mode else { return }
        if let status = try? programService.status(of: enrollment) { activeStatus = status }
    }

    /// Runs a service action, then reads the status again. A throw shows `failure` as a toast.
    @discardableResult
    private func act(_ failure: String, _ action: () throws -> Void) -> Bool {
        do {
            try action()
            refreshActive()
            return true
        } catch {
            presentToast(ToastValue(icon: Image(systemName: "xmark.circle"), message: failure))
            return false
        }
    }

    /// The dates of the sessions that are not done yet on the new weekdays, from today. The
    /// program's own days do not count as "already has a plan", so the sheet shows no note.
    private func movePreview(weekdays: Set<Int>, status: ProgramStatus) -> ProgramStartPreview {
        let remaining = max(program.sessionCount - status.doneSessions.count, 0)
        let dates = ProgramScheduler.dates(count: remaining, weekdays: weekdays, from: Date(), calendar: .current)
        return ProgramStartPreview(dates: dates, daysWithPlan: 0)
    }

    /// Asks first when another program is running; a complete one is ended by `start` itself.
    /// A read failure shows the failure toast and starts nothing, so a running program is never
    /// replaced without the question.
    private func startTapped() {
        do {
            if let current = try programService.activeEnrollment(),
               let status = try programService.status(of: current),
               !status.isComplete {
                replaceQuestion = ProgramDaysSelection.replaceQuestion(current: status.program.name, new: program.name)
            } else {
                isShowingDays = true
            }
        } catch {
            presentToast(ToastValue(icon: Image(systemName: "xmark.circle"),
                                    message: "Could not start the program"))
        }
    }

    /// A throw stays in the sheet, which shows the error above its button.
    private func start(_ weekdays: Set<Int>) throws {
        try programService.start(program, weekdays: weekdays)
        isShowingDays = false
        onStarted()
    }
}

/// One week block: "Week 1–2" over a one-line summary. A tap opens every exercise on its own line.
private struct WeekBlockRow: View {
    let block: PlanWeekBlock
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .top, spacing: ParkTheme.grid * 1.5) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(block.title)
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                    if isExpanded {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(block.exercises.enumerated()), id: \.offset) { _, exercise in
                                HStack(alignment: .firstTextBaseline, spacing: ParkTheme.grid) {
                                    Text(exercise.name)
                                        .foregroundStyle(ParkTheme.text)
                                    Spacer(minLength: ParkTheme.grid)
                                    Text(PlanExerciseText.structureLine(exercise))
                                        .foregroundStyle(ParkTheme.secondaryText)
                                        .multilineTextAlignment(.trailing)
                                }
                                .font(ParkTheme.label(.subheadline))
                            }
                        }
                        .padding(.top, 2)
                        .transition(.opacity)
                    } else {
                        Text(PlanExerciseText.summary(block.exercises))
                            .font(ParkTheme.label(.subheadline))
                            .foregroundStyle(ParkTheme.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isExpanded ? "Hides the exercises" : "Shows all exercises")
    }
}

// MARK: - Shared parts of the program and ready-workout screens

/// The coloured top card: chips, the Anton name and the summary.
struct PlanHero: View {
    let fill: Color
    let onFill: Color
    /// Ink text (lime, orange): the chips are light. Else they are a tint of the text colour.
    let hasDarkText: Bool
    var hasRule = false
    let chips: [String]
    let name: String
    let summary: String

    private static let corner: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowChips(items: chips, text: onFill,
                      background: hasDarkText ? Color.white.opacity(0.6) : onFill.opacity(0.16))

            Text(name.uppercased())
                .font(ParkTheme.display(44, relativeTo: .largeTitle))
                .foregroundStyle(onFill)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(summary)
                .font(ParkTheme.label(.body, weight: .medium))
                .foregroundStyle(onFill)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .overlay {
            if hasRule {
                RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                    .strokeBorder(ParkTheme.rule, lineWidth: 1)
            }
        }
    }
}

/// Small capsules that wrap to the next line when they do not fit.
private struct FlowChips: View {
    let items: [String]
    let text: Color
    let background: Color

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item)
                    .font(ParkTheme.label(.caption, weight: .semibold))
                    .foregroundStyle(text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(background, in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Left-aligned rows of views that wrap.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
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

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

/// The pinned bottom area: the buttons over a fade of the ground, so the list scrolls under it.
struct PlanBottomBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 12) { content }
            .padding(.horizontal, ParkTheme.margin)
            .padding(.top, ParkTheme.margin)
            .padding(.bottom, ParkTheme.grid)
            .frame(maxWidth: ParkTheme.columnWidth)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(
                    stops: [.init(color: ParkTheme.ground.opacity(0), location: 0),
                            .init(color: ParkTheme.ground, location: 0.35)],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom)
            }
    }
}

/// Full-width inverse slab (ink in light, chalk in dark), 56 pt, with a glyph in the inverse accent.
struct PlanPrimaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(ParkTheme.inverseAccent)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .foregroundStyle(ParkTheme.onInverse)
            }
            .font(ParkTheme.label(.headline, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Full-width outlined button on the surface colour, 56 pt.
struct PlanSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(ParkTheme.label(.headline, weight: .semibold))
                .foregroundStyle(ParkTheme.text)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ParkTheme.rule, lineWidth: 1.5))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
