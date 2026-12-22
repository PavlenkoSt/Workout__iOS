import SwiftUI

/// One GtG plan in the GtG tab: station chip, name, per-set value, today's chalk tally,
/// Anton "done/goal", today's total and the "+ perSet" button. A paused plan shows only
/// the first line.
struct GtgPlanRow: View {
    let plan: GtgPlan
    let station: StationColor
    /// "Today" is the day of `now`.
    let now: Date
    /// True while the log-value sheet of this plan is open.
    var isLoggingValue = false
    var onLog: () -> Void = {}
    var onLogValue: () -> Void = {}
    /// Pushes the plan screen. VoiceOver needs it: the row's navigation link is hidden.
    var onOpen: () -> Void = {}

    private var today: [GtgSet] { GtgProgress.setsToday(plan, now: now, calendar: .current) }

    var body: some View {
        let sets = today
        let done = sets.count
        let total = sets.reduce(0) { $0 + $1.value }
        let goalMet = done >= plan.setsGoal

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: ParkTheme.grid * 1.5) {
                StationChip(station: station, icon: GtgViewModel.icon(for: plan))
                    .opacity(plan.isActive ? 1 : 0.45)

                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.name)
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(ParkTheme.label(.subheadline))
                        .foregroundStyle(ParkTheme.secondaryText)
                        .lineLimit(1)
                }
                .layoutPriority(1)

                Spacer(minLength: 0)

                if plan.isActive {
                    if goalMet {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(ParkTheme.parkGreen)
                            .accessibilityHidden(true)
                    }
                    Text("\(done)/\(plan.setsGoal)")
                        .font(ParkTheme.display(24, relativeTo: .title2))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onOpen)
            .accessibilityAction(named: "Open plan", onOpen)

            if plan.isActive {
                HStack(alignment: .center, spacing: ParkTheme.margin) {
                    VStack(alignment: .leading, spacing: 6) {
                        ChalkTally(done: done, total: plan.setsGoal, color: ParkTheme.text)
                        Text("\(GtgViewModel.amount(total, unit: plan.unit)) today")
                            .font(ParkTheme.label(.footnote))
                            .foregroundStyle(ParkTheme.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    GtgLogButton(plan: plan, isLoggingValue: isLoggingValue, onLog: onLog, onLogValue: onLogValue)
                }
            }
        }
        .padding(.vertical, ParkTheme.grid)
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        let perSet = "\(GtgViewModel.amount(plan.perSet, unit: plan.unit)) per set"
        return plan.isActive ? perSet : "Paused · \(perSet)"
    }
}

/// One success haptic for one GtG set logged by the user. It fires from the tap, not from a
/// change of the data, so a set logged by a notification action does not buzz when the app returns.
enum GtgHaptic {
    static func logged() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// 56 pt inverse "+ perSet" slab. A tap logs one set of the per-set value; a long press
/// asks for another value and does not log.
struct GtgLogButton: View {
    let plan: GtgPlan
    /// True while the log-value sheet is open; its close ends the long press.
    var isLoggingValue = false
    var onLog: () -> Void = {}
    var onLogValue: () -> Void = {}

    static let height: CGFloat = 56

    /// Set when the long press fires, so the touch that ends it does not also log. Cleared by
    /// that touch, or when the sheet closes if the sheet cancelled the touch.
    @State private var didLongPress = false

    private var title: String {
        plan.unit == .sec ? "+ \(plan.perSet) s" : "+ \(plan.perSet)"
    }

    var body: some View {
        Button {
            if didLongPress {
                didLongPress = false
                return
            }
            GtgHaptic.logged()
            onLog()
        } label: {
            Text(title)
                .font(ParkTheme.display(24, relativeTo: .title2))
                .foregroundStyle(ParkTheme.onInverse)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 20)
                .frame(minWidth: 88, minHeight: Self.height)
                .background(ParkTheme.inverse, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.borderless)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                didLongPress = true
                onLogValue()
            }
        )
        .onChange(of: isLoggingValue) { _, open in
            if !open { didLongPress = false }
        }
        .accessibilityLabel("Log \(GtgViewModel.amount(plan.perSet, unit: plan.unit))")
        .accessibilityAction(named: "Log another value", onLogValue)
    }
}

#if DEBUG
#Preview("GtG rows") {
    let plan = GtgPlan(name: "Pull-ups", unit: .reps, perSet: 4)
    let hold = GtgPlan(name: "L-sit", unit: .sec, perSet: 15, setsGoal: 6)
    let paused = GtgPlan(name: "Dips", unit: .reps, perSet: 6, isActive: false)
    List {
        GtgPlanRow(plan: plan, station: .lime, now: .now)
        GtgPlanRow(plan: hold, station: .orange, now: .now)
        GtgPlanRow(plan: paused, station: .green, now: .now)
    }
    .listStyle(.insetGrouped)
}
#endif
