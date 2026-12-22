import SwiftUI

/// One compact Home row under the day header while a GtG plan is active:
/// "GtG · Pull-ups 4/8 · Dips 2/6 · +1". A tap opens the GtG tab; "+" logs one set
/// of the first active plan.
struct GtgTodayStrip: View {
    /// Active plans, in plan order.
    let plans: [GtgPlan]
    /// "Today" is the day of `now`.
    let now: Date
    var onLog: (GtgPlan) -> Void = { _ in }
    var onOpen: () -> Void = {}

    static let namedPlans = 2

    /// "GtG · Pull-ups 4/8 · Dips 2/6 · +1".
    static func summary(_ plans: [GtgPlan], now: Date, calendar: Calendar) -> String {
        let named = plans.prefix(namedPlans).map { plan in
            "\(plan.name) \(GtgProgress.setsToday(plan, now: now, calendar: calendar).count)/\(plan.setsGoal)"
        }
        let rest = plans.count - named.count
        return (["GtG"] + named + (rest > 0 ? ["+\(rest)"] : [])).joined(separator: " · ")
    }

    private var doneFirst: Int {
        plans.first.map { GtgProgress.setsToday($0, now: now, calendar: .current).count } ?? 0
    }

    var body: some View {
        HStack(spacing: ParkTheme.grid) {
            Button(action: onOpen) {
                HStack(spacing: ParkTheme.grid) {
                    Image(systemName: "bolt.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(ParkTheme.text)
                        .accessibilityHidden(true)
                    Text(Self.summary(plans, now: now, calendar: .current))
                        .font(ParkTheme.label(.subheadline, weight: .semibold))
                        .foregroundStyle(ParkTheme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens GtG")

            if let first = plans.first {
                Button {
                    onLog(first)
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.bold))
                        .foregroundStyle(ParkTheme.inverseAccent)
                        .frame(width: 36, height: 36)
                        .background(ParkTheme.inverse, in: Circle())
                        .frame(width: ParkTheme.minTap, height: ParkTheme.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log \(GtgViewModel.amount(first.perSet, unit: first.unit)) of \(first.name)")
                .padding(.trailing, 2)
            }
        }
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ParkTheme.rule, lineWidth: 1)
        )
        .sensoryFeedback(.success, trigger: doneFirst) { old, new in new > old }
    }
}

#if DEBUG
#Preview("GtG strip") {
    VStack {
        GtgTodayStrip(plans: [GtgPlan(name: "Pull-ups", unit: .reps, perSet: 4),
                              GtgPlan(name: "Dips", unit: .reps, perSet: 6),
                              GtgPlan(name: "L-sit", unit: .sec, perSet: 15)], now: .now)
    }
    .padding()
    .background(ParkTheme.ground)
}
#endif
