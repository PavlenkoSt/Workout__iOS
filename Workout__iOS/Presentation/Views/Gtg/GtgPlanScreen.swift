import SwiftData
import SwiftUI

private let setTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .short
    formatter.dateStyle = .none
    return formatter
}()

private enum GtgPlanSheetType: Identifiable {
    case edit, retest, logValue
    var id: Int { hashValue }
}

/// Plan detail: today's sets (swipe to delete), the last 14 days, best day and streak,
/// "Retest max" when the max is old or missing, and Edit / Pause / Delete.
struct GtgPlanScreen: View {
    let plan: GtgPlan
    let station: StationColor
    let now: Date
    var onLog: (Int?) -> Void = { _ in }
    var onDeleteSet: (GtgSet) -> Void = { _ in }
    var onUpdate: (GtgPlanFields) -> Void = { _ in }
    var onRetest: (_ max: Int, _ perSet: Int) -> Void = { _, _ in }
    /// Returns false when a resume needs Pro.
    var onSetPaused: (Bool) -> Bool = { _ in true }
    var onDelete: () -> Void = {}
    var presentPaywall: () -> Void = {}

    @State private var activeSheet: GtgPlanSheetType?
    @State private var editHeight: CGFloat = 0
    @State private var retestHeight: CGFloat = 0
    @State private var logHeight: CGFloat = 0
    @State private var isConfirmingDelete = false

    private var calendar: Calendar { .current }

    var body: some View {
        let today = GtgProgress.setsToday(plan, now: now, calendar: calendar)

        List {
            Section {
                history
                    .listRowBackground(ParkTheme.surface)
            } header: {
                // A section header, not a row: inset-grouped rows are clipped to the
                // section's rounded corners, which cut the first letter of the title.
                VStack(alignment: .leading, spacing: ParkTheme.margin) {
                    titleHeader(done: today.count)
                    if plan.isActive && GtgProgress.needsRetest(plan, now: now) {
                        retestCard
                    }
                    caption("Last 14 days")
                }
                .textCase(nil)
                .listRowInsets(EdgeInsets())
            }

            Section {
                todayRows(today)
            } header: {
                caption("Today").textCase(nil).listRowInsets(EdgeInsets())
            }

            Section {
                Button {
                    if !onSetPaused(plan.isActive) { presentPaywall() }
                } label: {
                    actionLabel(plan.isActive ? "Pause plan" : "Resume plan",
                                systemImage: plan.isActive ? "pause.fill" : "play.fill",
                                color: ParkTheme.text)
                }
                .listRowBackground(ParkTheme.surface)
                .listRowSeparatorTint(ParkTheme.rule)

                Button {
                    isConfirmingDelete = true
                } label: {
                    actionLabel("Delete plan", systemImage: "trash", color: Color(.systemRed))
                }
                .listRowBackground(ParkTheme.surface)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
        .contentMargins(.bottom, ParkTheme.margin * 2, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background {
            SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck, density: 0.06)
                .drawingGroup()
                .ignoresSafeArea()
        }
        // The Anton headline is the visible title. The navigation title stays for VoiceOver
        // and Back labels; the empty principal item keeps it out of the bar.
        .navigationTitle(plan.name)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { activeSheet = .edit }
                    .tint(ParkTheme.text)
            }
        }
        .tint(ParkTheme.text)
        .confirmationDialog("Delete \(plan.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete plan", role: .destructive, action: onDelete)
        } message: {
            Text("Its logged sets go with it.")
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .edit:
                GtgPlanSheet(planToEdit: plan) { fields in
                    onUpdate(fields)
                    activeSheet = nil
                }
                .parkSheetDetent($editHeight)
            case .retest:
                GtgRetestSheet(plan: plan) { max, perSet in
                    onRetest(max, perSet)
                    activeSheet = nil
                }
                .parkSheetDetent($retestHeight)
            case .logValue:
                GtgLogValueSheet(plan: plan) { value in
                    onLog(value)
                    activeSheet = nil
                }
                .parkSheetDetent($logHeight)
            }
        }
    }

    // MARK: - Header

    private func titleHeader(done: Int) -> some View {
        HStack(alignment: .center, spacing: ParkTheme.margin) {
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.name.uppercased())
                    .font(ParkTheme.display(34, relativeTo: .largeTitle))
                    .foregroundStyle(ParkTheme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle(done: done))
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if plan.isActive {
                GtgLogButton(plan: plan, isLoggingValue: activeSheet == .logValue,
                             onLog: { onLog(nil) }, onLogValue: { activeSheet = .logValue })
            }
        }
        .sensoryFeedback(.success, trigger: done) { old, new in new > old }
    }

    private func subtitle(done: Int) -> String {
        let perSet = "\(GtgViewModel.amount(plan.perSet, unit: plan.unit)) per set"
        let progress = "\(done) of \(plan.setsGoal) sets today"
        return plan.isActive ? "\(perSet) · \(progress)" : "Paused · \(perSet)"
    }

    private func caption(_ title: String) -> some View {
        Text(title)
            .font(ParkTheme.label(.footnote, weight: .semibold))
            .foregroundStyle(ParkTheme.secondaryText)
    }

    private var retestCard: some View {
        HStack(spacing: ParkTheme.margin) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Time to retest")
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                Text(retestText)
                    .font(ParkTheme.label(.footnote))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                activeSheet = .retest
            } label: {
                Text("Retest max")
                    .font(ParkTheme.label(.subheadline, weight: .semibold))
                    .foregroundStyle(ParkTheme.onInverse)
                    .padding(.horizontal, ParkTheme.margin)
                    .frame(minHeight: ParkTheme.minTap)
                    .background(ParkTheme.inverse, in: Capsule())
                    .contentShape(Capsule())
                    .fixedSize()
            }
            .buttonStyle(.plain)
        }
        .padding(ParkTheme.margin)
        .background(station.fill.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(station.fill, lineWidth: 1.5)
        )
    }

    private var retestText: String {
        guard let max = plan.maxValue, let tested = plan.maxTestedAt else {
            return "Test your max to set the per-set value."
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: tested),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        return "Max \(GtgViewModel.amount(max, unit: plan.unit)), \(days) days ago."
    }

    // MARK: - Today

    @ViewBuilder
    private func todayRows(_ sets: [GtgSet]) -> some View {
        if sets.isEmpty {
            Text("No sets yet today")
                .font(ParkTheme.label(.headline, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, ParkTheme.grid)
                .listRowBackground(ParkTheme.surface)
        }
        ForEach(Array(sets.reversed().enumerated()), id: \.element.persistentModelID) { index, set in
            HStack(spacing: ParkTheme.margin) {
                Text("Set \(sets.count - index)")
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                Text(setTimeFormatter.string(from: set.loggedAt))
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .monospacedDigit()
                Spacer(minLength: 0)
                Text(GtgViewModel.amount(set.value, unit: plan.unit))
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
            }
            .listRowBackground(ParkTheme.surface)
            .listRowSeparatorTint(ParkTheme.rule)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    onDeleteSet(set)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    // MARK: - History

    private var history: some View {
        let days = GtgProgress.dayTotals(plan, days: 14, now: now, calendar: calendar)
        let goalTotal = plan.perSet * plan.setsGoal
        return VStack(alignment: .leading, spacing: ParkTheme.margin) {
            GtgHistoryBars(days: days.map { ($0.day, $0.total) }, goalTotal: goalTotal,
                           station: station, calendar: calendar)
                .frame(height: 120)

            HStack(spacing: ParkTheme.margin) {
                stat("Best day", value: "\(GtgProgress.bestDayTotal(plan, calendar: calendar))",
                     unit: plan.unit == .sec ? "s" : "reps")
                stat("Streak", value: "\(GtgProgress.streak(plan, now: now, calendar: calendar))",
                     unit: "days")
            }
        }
        .padding(.vertical, ParkTheme.grid)
    }

    private func stat(_ title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(ParkTheme.label(.caption, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(ParkTheme.display(28, relativeTo: .title))
                    .foregroundStyle(ParkTheme.text)
                Text(unit)
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func actionLabel(_ title: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: 24)
            Text(title)
                .font(ParkTheme.label(.body, weight: .semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(color)
        .frame(minHeight: ParkTheme.minTap)
        .contentShape(Rectangle())
    }
}

/// Day totals of the last 14 days as bars, today last, with a dashed line at the day goal
/// (per set × sets). Days that met the goal fill in the station colour.
struct GtgHistoryBars: View {
    let days: [(day: Date, total: Int)]
    let goalTotal: Int
    let station: StationColor
    let calendar: Calendar

    private static let labelHeight: CGFloat = 16

    var body: some View {
        let top = CGFloat(max(goalTotal, days.map(\.total).max() ?? 0, 1))
        GeometryReader { proxy in
            let chartHeight = proxy.size.height - Self.labelHeight - 4
            let goalY = chartHeight * (1 - CGFloat(goalTotal) / top)
            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(barColor(day.total))
                                .frame(height: day.total > 0 ? Swift.max(3, chartHeight * CGFloat(day.total) / top) : 2)
                            Text(label(for: day.day, index: index))
                                .font(ParkTheme.label(.caption2, weight: index == days.count - 1 ? .bold : .regular))
                                .foregroundStyle(ParkTheme.secondaryText)
                                .frame(height: Self.labelHeight)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                if goalTotal > 0 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: goalY))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: goalY))
                    }
                    .stroke(ParkTheme.text.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func barColor(_ total: Int) -> Color {
        guard total > 0 else { return ParkTheme.rule }
        return goalTotal > 0 && total >= goalTotal ? station.fill : ParkTheme.steel
    }

    /// One-letter weekday; today's is bold.
    private func label(for day: Date, index: Int) -> String {
        let symbols = calendar.veryShortWeekdaySymbols
        return symbols[calendar.component(.weekday, from: day) - 1]
    }

    private var accessibilityText: String {
        let goalDays = days.filter { goalTotal > 0 && $0.total >= goalTotal }.count
        return "Last 14 days: goal met on \(goalDays) days. Today \(days.last?.total ?? 0)."
    }
}

/// "Retest max": a new max fills per set at 50 %, editable before saving.
struct GtgRetestSheet: View {
    let plan: GtgPlan
    var onSave: (_ max: Int, _ perSet: Int) -> Void = { _, _ in }

    @State private var max = ""
    @State private var perSet = ""
    @State private var maxError: String?
    @State private var perSetError: String?

    private func submit() {
        let validMax = FormValidation.positiveInt(max)
        let validPerSet = FormValidation.positiveInt(perSet)
        maxError = validMax == nil ? FormValidation.positiveMessage : nil
        perSetError = validPerSet == nil ? FormValidation.positiveMessage : nil
        guard let validMax, let validPerSet else { return }
        onSave(validMax, validPerSet)
    }

    var body: some View {
        let unitWord = plan.unit == .sec ? "s" : "reps"
        ParkSheet(title: "Retest max", confirmTitle: "Save", onConfirm: submit) {
            Text("One all-out set, rested. Per set is half of it.")
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 12) {
                ParkField("Your max, \(unitWord)", text: $max, error: $maxError, keyboard: .numberPad,
                          inputFilter: { String($0.filter(\.isNumber).prefix(4)) },
                          onValueChange: { newValue in
                              guard let value = FormValidation.positiveInt(newValue) else {
                                  maxError = newValue.isEmpty ? nil : FormValidation.positiveMessage
                                  return
                              }
                              maxError = nil
                              perSet = String(GtgProgress.perSet(fromMax: value))
                              perSetError = nil
                          })
                ParkField("Per set, \(unitWord)", text: $perSet, error: $perSetError, keyboard: .numberPad,
                          inputFilter: { String($0.filter(\.isNumber).prefix(4)) },
                          onValueChange: { newValue in
                              perSetError = newValue.isEmpty || FormValidation.positiveInt(newValue) != nil
                                  ? nil : FormValidation.positiveMessage
                          })
            }
        }
        .onAppear {
            perSet = String(plan.perSet)
        }
    }
}
