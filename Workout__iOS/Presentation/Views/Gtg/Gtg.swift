import SwiftData
import SwiftUI

/// The GtG tab: one row per active plan with today's tally and the "+ perSet" button,
/// paused plans below, and the plan screen pushed from a row.
struct Gtg: View {
    @ObservedObject var viewModel: GtgViewModel
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}

    @Query(sort: [SortDescriptor(\GtgPlan.order), SortDescriptor(\GtgPlan.createdAt)])
    private var plans: [GtgPlan]

    @State private var path: [GtgPlan] = []
    /// "Today" for the rows; moves on at midnight and when the app returns.
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            GtgContent(
                plans: plans,
                now: now,
                monetizationState: monetizationState,
                presentPaywall: presentPaywall,
                canAddPlan: { viewModel.canActivateAnotherPlan },
                onCreate: { fields in
                    if viewModel.create(fields) == .needsPro { presentPaywall() }
                },
                onLog: { plan, value in viewModel.log(plan, value: value) },
                onOpen: { path.append($0) }
            )
            .navigationDestination(for: GtgPlan.self) { plan in
                GtgPlanScreen(
                    plan: plan,
                    station: GtgViewModel.stations(for: plans)[plan.id] ?? .lime,
                    now: now,
                    onLog: { viewModel.log(plan, value: $0) },
                    onDeleteSet: { viewModel.deleteSet($0) },
                    onUpdate: { viewModel.update(plan, with: $0) },
                    onRetest: { max, perSet in viewModel.updateMax(plan, max: max, perSet: perSet) },
                    onSetPaused: { viewModel.setPaused(plan, $0) },
                    onDelete: {
                        path.removeAll()
                        // Delete after the pop, so the closing screen never reads a deleted plan.
                        Task {
                            try? await Task.sleep(for: .milliseconds(450))
                            viewModel.delete(plan)
                        }
                    },
                    presentPaywall: presentPaywall
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            now = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = Date() }
        }
    }
}

struct GtgContent: View {
    var plans: [GtgPlan]
    var now: Date
    let monetizationState: MonetizationState
    var presentPaywall: () -> Void = {}
    var canAddPlan: () -> Bool = { true }
    var onCreate: (GtgPlanFields) -> Void = { _ in }
    var onLog: (GtgPlan, Int?) -> Void = { _, _ in }
    var onOpen: (GtgPlan) -> Void = { _ in }

    @State private var isShowingSheet = false
    @State private var sheetHeight: CGFloat = 0
    @State private var planToLogValue: GtgPlan?
    @State private var logHeight: CGFloat = 0

    private var active: [GtgPlan] { plans.filter(\.isActive) }
    private var paused: [GtgPlan] { plans.filter { !$0.isActive } }

    private func addPlan() {
        if canAddPlan() {
            isShowingSheet = true
        } else {
            presentPaywall()
        }
    }

    private var headline: some View {
        Text("GTG")
            .font(ParkTheme.display(34, relativeTo: .largeTitle))
            .foregroundStyle(ParkTheme.text)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private func caption(_ title: String) -> some View {
        Text(title)
            .font(ParkTheme.label(.footnote, weight: .semibold))
            .foregroundStyle(ParkTheme.secondaryText)
    }

    private func row(_ plan: GtgPlan, station: StationColor) -> some View {
        GtgPlanRow(
            plan: plan,
            station: station,
            now: now,
            isLoggingValue: planToLogValue?.id == plan.id,
            onLog: { onLog(plan, nil) },
            onLogValue: { planToLogValue = plan },
            onOpen: { onOpen(plan) }
        )
        // A tap on the row pushes the plan screen. The link sits hidden behind the row: a
        // chevron would float between the count and the "+" button.
        .background {
            NavigationLink(value: plan) { EmptyView() }
                .opacity(0)
        }
        .listRowBackground(ParkTheme.surface)
        .listRowSeparatorTint(ParkTheme.rule)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    var body: some View {
        let stations = GtgViewModel.stations(for: plans)

        ZStack(alignment: .bottomTrailing) {
            SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.speck, density: 0.06)
                // One flattened layer: the list scrolls over it without redrawing the speckles.
                .drawingGroup()
                .ignoresSafeArea()

            List {
                if plans.isEmpty {
                    Section {
                        GtgEmptyState(onCreate: addPlan)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    } header: {
                        headline
                            .textCase(nil)
                            .listRowInsets(EdgeInsets())
                            .padding(.bottom, ParkTheme.margin)
                    }
                }

                if !plans.isEmpty {
                    Section {
                        ForEach(active) { plan in
                            row(plan, station: stations[plan.id] ?? .lime)
                        }
                        if active.isEmpty && !plans.isEmpty {
                            Text("No active plans")
                                .font(ParkTheme.label(.headline, weight: .semibold))
                                .foregroundStyle(ParkTheme.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, ParkTheme.grid)
                                .listRowBackground(ParkTheme.surface)
                        }
                    } header: {
                        // The headline sits in the first section's header, not in a row:
                        // inset-grouped rows are clipped to the section's rounded corners.
                        VStack(alignment: .leading, spacing: ParkTheme.grid) {
                            headline
                                .padding(.bottom, ParkTheme.grid)
                            if !paused.isEmpty { caption("Active") }
                        }
                        .textCase(nil)
                        .listRowInsets(EdgeInsets())
                        .padding(.bottom, paused.isEmpty ? ParkTheme.margin : 0)
                    }
                }

                if !paused.isEmpty {
                    Section {
                        ForEach(paused) { plan in
                            row(plan, station: stations[plan.id] ?? .lime)
                        }
                    } header: {
                        caption("Paused")
                            .textCase(nil)
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, ParkTheme.grid, for: .scrollContent)
            // Clearance for the add button when the list is scrolled to its end.
            .contentMargins(.bottom, ParkTheme.floatingClearance, for: .scrollContent)
            .scrollContentBackground(.hidden)

            Button(action: addPlan) {
                FloatingBtn()
            }
            .accessibilityLabel("New GtG plan")
            .padding()

            ProIndicator(monetizationState: monetizationState, presentPaywall: presentPaywall)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding()
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $isShowingSheet) {
            GtgPlanSheet { fields in
                onCreate(fields)
                isShowingSheet = false
            }
            .presentationDragIndicator(.visible)
            .parkSheetDetent($sheetHeight)
        }
        .sheet(item: $planToLogValue) { plan in
            GtgLogValueSheet(plan: plan) { value in
                onLog(plan, value)
                planToLogValue = nil
            }
            .parkSheetDetent($logHeight)
        }
    }
}

/// No plans yet: chip, "Grease the groove", the one-line idea and "Create plan".
struct GtgEmptyState: View {
    var onCreate: () -> Void = {}

    var body: some View {
        VStack(spacing: ParkTheme.margin) {
            StationChip(station: .lime, icon: .reps, size: 76)

            VStack(spacing: 6) {
                Text("Grease the groove")
                    .font(ParkTheme.label(.headline, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
                Text("Short, easy sets through the day. Never to failure.")
                    .font(ParkTheme.label(.subheadline))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)

            Button(action: onCreate) {
                HStack(spacing: ParkTheme.grid) {
                    Image(systemName: "plus")
                        .font(.body.weight(.bold))
                        .foregroundStyle(ParkTheme.inverseAccent)
                    Text("Create plan")
                        .font(ParkTheme.label(.body, weight: .semibold))
                        .foregroundStyle(ParkTheme.onInverse)
                }
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .background(ParkTheme.inverse, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 42)
        .padding(.horizontal, ParkTheme.margin)
    }
}

#if DEBUG
#Preview("GtG empty") {
    GtgContent(plans: [], now: .now, monetizationState: MonetizationState(isLoading: false))
}
#endif
