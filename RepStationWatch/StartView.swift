import Combine
import SwiftUI

/// The first screen: a message before any snapshot, the Pro lock, or today's workout and the GtG plans.
struct StartView: View {
    let store: WatchStore
    /// Opens the workout pager for today. nil disables "Start workout" (previews).
    var onStartWorkout: ((WatchDay) -> Void)?

    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let snapshot = store.snapshot(at: now) {
                if snapshot.isPro {
                    StartList(snapshot: snapshot, now: now, isPlanOutdated: store.isPlanOutdated(at: now),
                              onStartWorkout: onStartWorkout) { plan in
                        store.logGtg(planID: plan.id, value: plan.perSet)
                    }
                } else {
                    ProLockView()
                }
            } else {
                MessageView(text: "Open Rep Station on your iPhone.")
            }
        }
        .containerBackground(WatchTheme.ink.gradient, for: .navigation)
        .background(WatchTheme.ink)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            now = Date()
        }
    }
}

private struct MessageView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(WatchTheme.label(16, semibold: true))
            .foregroundStyle(WatchTheme.chalk)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 8)
    }
}

private struct StartList: View {
    let snapshot: WatchSnapshot
    let now: Date
    /// The snapshot does not reach today, so a missing day means an old plan, not a rest day.
    let isPlanOutdated: Bool
    let onStartWorkout: ((WatchDay) -> Void)?
    let onGtg: (WatchGtgPlan) -> Void

    private var today: WatchDay? { snapshot.day(for: now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Today")
                if let today, !today.cards.isEmpty {
                    ForEach(today.cards, id: \.id) { card in
                        CardRow(card: card)
                    }
                    Button("Start workout") { onStartWorkout?(today) }
                        .buttonStyle(LimeButtonStyle())
                        .disabled(onStartWorkout == nil)
                } else {
                    Text(today == nil && isPlanOutdated
                         ? "Open Rep Station on your iPhone to update your plan."
                         : "No workout today — plan it on your iPhone")
                        .font(WatchTheme.label(15))
                        .foregroundStyle(WatchTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !snapshot.gtgPlans.isEmpty {
                    SectionTitle(text: "GtG")
                        .padding(.top, 6)
                    ForEach(snapshot.gtgPlans, id: \.id) { plan in
                        GtgRow(plan: plan) { onGtg(plan) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(WatchTheme.label(12, semibold: true, relativeTo: .footnote))
            .foregroundStyle(WatchTheme.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct CardRow: View {
    let card: WatchCard

    private var done: Int { card.steps.filter(\.isDone).count }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(card.title)
                .font(WatchTheme.label(15, semibold: true))
                .foregroundStyle(WatchTheme.chalk)
                .lineLimit(2)
            Spacer(minLength: 4)
            Text("\(done)/\(card.steps.count)")
                .font(WatchTheme.display(20))
                .foregroundStyle(done == card.steps.count && done > 0 ? WatchTheme.lime : WatchTheme.chalk)
                .monospacedDigit()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(WatchTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(card.title), \(done) of \(card.steps.count) \(card.isLadder ? "steps" : "sets") done")
    }
}

private struct GtgRow: View {
    let plan: WatchGtgPlan
    let onLog: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.name)
                    .font(WatchTheme.label(15, semibold: true))
                    .foregroundStyle(WatchTheme.chalk)
                    .lineLimit(2)
                Text("\(plan.setsToday) / \(plan.setsGoal)")
                    .font(WatchTheme.display(18))
                    .foregroundStyle(plan.setsToday >= plan.setsGoal ? WatchTheme.lime : WatchTheme.secondaryText)
                    .monospacedDigit()
            }
            Spacer(minLength: 4)
            Button(action: onLog) {
                Text("+\(plan.perSet)")
                    .font(WatchTheme.display(26))
                    .monospacedDigit()
                    .frame(minWidth: 56, minHeight: 48)
            }
            .buttonStyle(LimeButtonStyle(fullWidth: false))
            .accessibilityLabel("Log \(plan.perSet) \(plan.unitLabel) of \(plan.name)")
        }
        .padding(.vertical, 6)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .background(WatchTheme.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Lime fill, ink text.
struct LimeButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(WatchTheme.label(16, semibold: true))
            .foregroundStyle(WatchTheme.ink)
            .padding(.vertical, fullWidth ? 10 : 0)
            .padding(.horizontal, fullWidth ? 0 : 6)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(WatchTheme.lime, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(Capsule())
    }
}
