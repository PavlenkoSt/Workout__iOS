//
//  WorkoutScreen.swift
//  Workout__iOS
//

import SwiftData
import SwiftUI
import UIKit

/// Full-screen workout: one exercise per page, vertical snap to the next.
struct WorkoutScreen: View {
    let day: TrainingDay
    @ObservedObject var viewModel: WorkoutViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var currentID: PersistentIdentifier?
    @State private var isShowingPlan = false
    @State private var previousIdleTimerDisabled = false
    @State private var isShowingReps = false
    @State private var hapticFiredFor: Date?

    init(day: TrainingDay, viewModel: WorkoutViewModel) {
        self.init(day: day, viewModel: viewModel, startIndex: nil)
    }

    /// `startIndex` overrides the start card (used by previews).
    init(day: TrainingDay, viewModel: WorkoutViewModel, startIndex: Int?) {
        self.day = day
        self.viewModel = viewModel
        let cards = WorkoutCard.makeCards(from: day.exercises)
        let start: WorkoutCard?
        if let startIndex, cards.indices.contains(startIndex) {
            start = cards[startIndex]
        } else {
            start = cards.first { !$0.isComplete } ?? cards.last
        }
        _currentID = State(initialValue: start?.id)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, d MMM"
        return formatter
    }()

    /// Rebuilt on every body pass so SwiftUI re-reads the observable models.
    private var cards: [WorkoutCard] { WorkoutCard.makeCards(from: day.exercises) }

    var body: some View {
        let cards = self.cards
        let currentIndex = cards.firstIndex { $0.id == currentID } ?? 0

        VStack(spacing: 0) {
            topBar(cards: cards, currentIndex: currentIndex)
            pages(cards: cards)
        }
        .background(WorkoutTheme.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled }
        .onChange(of: currentID) { viewModel.valueOverride = nil }
        .sheet(isPresented: $isShowingPlan) {
            WorkoutPlanSheet(cards: cards, currentID: currentID) { id in
                withAnimation { currentID = id }
            }
        }
        .sheet(isPresented: $isShowingReps) {
            if cards.indices.contains(currentIndex), let step = cards[currentIndex].currentStep {
                let card = cards[currentIndex]
                RepsOverrideSheet(
                    initialValue: viewModel.valueOverride ?? step.target,
                    unit: card.kind == .seconds ? "sec" : "reps"
                ) { value in
                    viewModel.valueOverride = value
                }
            }
        }
    }

    // MARK: Top bar

    private func topBar(cards: [WorkoutCard], currentIndex: Int) -> some View {
        HStack(spacing: WorkoutTheme.grid) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(WorkoutTheme.ink)
                    .frame(width: WorkoutTheme.minTap, height: WorkoutTheme.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close workout")

            Button { isShowingPlan = true } label: {
                HStack(spacing: 4) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        Capsule()
                            .fill(segmentColor(card: card, index: index, currentIndex: currentIndex))
                            .frame(height: 3)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: WorkoutTheme.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Workout plan")
            .accessibilityValue("\(cards.filter(\.isComplete).count) of \(cards.count) exercises done")

            VStack(alignment: .trailing, spacing: 2) {
                Text(Self.dateFormatter.string(from: day.date))
                    .font(WorkoutTheme.label)
                    .foregroundStyle(WorkoutTheme.ink)
                Text("Exercise \(min(currentIndex + 1, cards.count)) of \(cards.count)")
                    .font(WorkoutTheme.label)
                    .foregroundStyle(WorkoutTheme.muted)
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
        .padding(.leading, WorkoutTheme.grid)
        .padding(.trailing, WorkoutTheme.margin)
        .padding(.bottom, WorkoutTheme.grid)
        .background(WorkoutTheme.background)
    }

    private func segmentColor(card: WorkoutCard, index: Int, currentIndex: Int) -> Color {
        if index == currentIndex { return WorkoutTheme.accent }
        return card.isComplete ? WorkoutTheme.ink : WorkoutTheme.pending
    }

    // MARK: Pages

    private func pages(cards: [WorkoutCard]) -> some View {
        // The scroll view runs under the home indicator so that one page is
        // exactly one scroll-view height; each page pads itself back.
        GeometryReader { proxy in
            pageScroll(cards: cards, bottomInset: proxy.safeAreaInsets.bottom)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func pageScroll(cards: [WorkoutCard], bottomInset: CGFloat) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    let isLast = index == cards.count - 1
                    WorkoutCardPage(
                        card: card,
                        isCurrent: card.id == currentID,
                        isLast: isLast,
                        nextCard: isLast ? nil : cards[index + 1],
                        viewModel: viewModel,
                        timer: viewModel.restTimer,
                        onLog: { log(card: card, isLast: isLast, next: isLast ? nil : cards[index + 1]) },
                        onAdvance: { scroll(to: isLast ? nil : cards[index + 1]) },
                        onFinish: { dismiss() },
                        onShowPlan: { isShowingPlan = true },
                        onShowReps: {
                            withAnimation { currentID = card.id }
                            isShowingReps = true
                        },
                        onRestEnd: restEnded
                    )
                    .padding(.bottom, bottomInset)
                    .containerRelativeFrame(.vertical)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentID)
        .scrollIndicators(.hidden)
    }

    // MARK: Actions

    private func log(card: WorkoutCard, isLast: Bool, next: WorkoutCard?) {
        let outcome = viewModel.logNextSet(in: card, isLastCard: isLast)
        guard outcome == .logged(cardCompleted: true), let next else { return }
        let cardID = card.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            // Do not move if the athlete already moved away.
            guard currentID == cardID else { return }
            withAnimation(.snappy) { currentID = next.id }
        }
    }

    private func scroll(to card: WorkoutCard?) {
        guard let card else { return }
        withAnimation(.snappy) { currentID = card.id }
    }

    /// Fires the "Go" haptic once for each rest end.
    private func restEnded() {
        guard let endsAt = viewModel.restTimer.endsAt, hapticFiredFor != endsAt else { return }
        hapticFiredFor = endsAt
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Previews

#if DEBUG
struct PreviewRestNotifier: RestNotifying {
    func schedule(at date: Date, exerciseName: String) {}
    func cancel() {}
}

@MainActor
enum WorkoutPreviewData {
    static func container() -> ModelContainer {
        try! ModelContainer(
            for: TrainingDay.self, TrainingExercise.self, SetLog.self,
            configurations: .init(isStoredInMemoryOnly: true)
        )
    }

    /// Pull-ups ladder 1 → 5, Dips 3 × 10, Plank 3 × 45 s, Hand balance session.
    static func day(in context: ModelContext, ladderDone: Int = 0, dipsDone: Int = 0,
                    plankDone: Int = 0, sessionDone: Int = 0) -> TrainingDay {
        let day = TrainingDay(date: Date())
        context.insert(day)
        let group = UUID()
        var exercises: [TrainingExercise] = []
        for rung in 1...5 {
            let ex = TrainingExercise(name: "Pull-ups", order: rung - 1, sets: 1, reps: rung, rest: 120,
                                      setsDone: rung <= ladderDone ? 1 : 0, trainingDay: day, type: .ladder)
            ex.ladderGroupID = group
            exercises.append(ex)
        }
        exercises.append(TrainingExercise(name: "Dips", order: 5, sets: 3, reps: 10, rest: 90,
                                          setsDone: dipsDone, trainingDay: day, type: .dynamic))
        exercises.append(TrainingExercise(name: "Plank", order: 6, sets: 3, reps: 45, rest: 60,
                                          setsDone: plankDone, trainingDay: day, type: .staticType))
        exercises.append(TrainingExercise(name: "Hand balance", order: 7, sets: 1, reps: 1, rest: 0,
                                          setsDone: sessionDone, trainingDay: day, type: .handBalanceSession))
        exercises.forEach(context.insert)
        day.exercises = exercises
        return day
    }

    /// A rest timer that has `left` seconds of `total` remaining (negative = expired).
    static func viewModel(context: ModelContext, restLeft: Int? = nil, restTotal: Int = 120,
                          suite: String) -> WorkoutViewModel {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let elapsed = TimeInterval(restTotal - (restLeft ?? 0))
        let timer = RestTimer(defaults: defaults, notifier: PreviewRestNotifier(),
                              now: { Date().addingTimeInterval(-elapsed) })
        if restLeft != nil { timer.start(seconds: restTotal, exerciseName: "Preview") }
        return WorkoutViewModel(repository: TrainingRepository(context: context), restTimer: timer)
    }
}

#Preview("Ladder, rungs 1–3 done, rest 0:48") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    let day = WorkoutPreviewData.day(in: context, ladderDone: 3)
    let vm = WorkoutPreviewData.viewModel(context: context, restLeft: 48, suite: "preview.workout.ladder")
    return WorkoutScreen(day: day, viewModel: vm)
        .modelContainer(container)
}

#Preview("Reps card complete") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    let day = WorkoutPreviewData.day(in: context, ladderDone: 5, dipsDone: 3)
    let vm = WorkoutPreviewData.viewModel(context: context, restLeft: 75, restTotal: 90, suite: "preview.workout.reps")
    return WorkoutScreen(day: day, viewModel: vm, startIndex: 1)
        .modelContainer(container)
}

#Preview("Session card") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    let day = WorkoutPreviewData.day(in: context, ladderDone: 5, dipsDone: 3, plankDone: 3)
    let vm = WorkoutPreviewData.viewModel(context: context, suite: "preview.workout.session")
    return WorkoutScreen(day: day, viewModel: vm)
        .modelContainer(container)
}

#Preview("Last card complete") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    let day = WorkoutPreviewData.day(in: context, ladderDone: 5, dipsDone: 3, plankDone: 3, sessionDone: 1)
    let vm = WorkoutPreviewData.viewModel(context: context, restLeft: -10, suite: "preview.workout.last")
    return WorkoutScreen(day: day, viewModel: vm)
        .modelContainer(container)
}
#endif
