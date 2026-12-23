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
    /// Called when the screen has closed, with the workout to save to Apple Health
    /// (nil when no set was logged in this session).
    var onClosed: (HealthWorkoutRequest?) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentID: PersistentIdentifier?
    @State private var isShowingPlan = false
    @State private var previousIdleTimerDisabled = false
    @State private var hapticFiredFor: Date?
    /// Bumped with the rest-end haptic; the rest ring pulses on each change.
    @State private var restPulse = 0
    @State private var openedAt = Date()
    /// Finish tap time; nil when the screen closes with Close.
    @State private var finishedAt: Date?
    @State private var histories: [PersistentIdentifier: ExerciseHistory] = [:]
    /// Timed holds by card id. At most one runs; it survives re-renders and is derived from dates.
    @State private var holds: [PersistentIdentifier: HoldTimer] = [:]
    /// A cancel that waits for "Discard this hold?".
    @State private var pendingDiscard: PendingDiscard?
    /// Scroll position in pages (1.5 = half way from page 1 to page 2). Drives the header band.
    @State private var pagePosition: CGFloat = 0

    init(day: TrainingDay, viewModel: WorkoutViewModel,
         onClosed: @escaping (HealthWorkoutRequest?) -> Void = { _ in }) {
        self.init(day: day, viewModel: viewModel, startIndex: nil, onClosed: onClosed)
    }

    /// `startIndex` overrides the start card (used by previews).
    init(day: TrainingDay, viewModel: WorkoutViewModel, startIndex: Int?,
         onClosed: @escaping (HealthWorkoutRequest?) -> Void = { _ in }) {
        self.day = day
        self.viewModel = viewModel
        self.onClosed = onClosed
        let cards = WorkoutCard.makeCards(from: day.exercises)
        let start: WorkoutCard?
        if let startIndex, cards.indices.contains(startIndex) {
            start = cards[startIndex]
        } else {
            start = cards.first { !$0.isComplete } ?? cards.last
        }
        _currentID = State(initialValue: start?.id)
    }

    var body: some View {
        // Rebuilt on every body pass so SwiftUI re-reads the observable models.
        let (cards, stations) = Stations.cardsWithColors(for: day.exercises)
        let band = headerBand(cards: cards, stations: stations)
        let currentIndex = cards.firstIndex { $0.id == currentID }
        let currentCard = currentIndex.map { cards[$0] }
        let nextCard = currentIndex.flatMap { $0 + 1 < cards.count ? cards[$0 + 1] : nil }

        // The scroll view runs under the status bar and the home indicator so that
        // one page is exactly one screen; each page pads itself back.
        GeometryReader { proxy in
            let screenHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let isCompact = screenHeight < WorkoutLayout.compactHeight
            pageScroll(cards: cards, stations: stations, safeArea: proxy.safeAreaInsets)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    let height = geometry.containerSize.height
                    return height > 0 ? (geometry.contentOffset.y + geometry.contentInsets.top) / height : 0
                } action: { _, position in
                    pagePosition = position
                }
                // The header is the same on every page, so it stays in place over the pages.
                // Its band blends from this page's colour to the next one's as the pages move,
                // so the header never sits on the dark gap between pages.
                .overlay(alignment: .top) {
                    WorkoutHeader(
                        cards: cards,
                        currentIndex: band.index,
                        workoutStart: viewModel.workoutStart(for: day, openedAt: openedAt),
                        ink: band.ink,
                        onClose: requestClose,
                        onShowPlan: showPlan,
                        canShowPlan: activeHold == nil,
                        // Undo under a running hold would reopen another step under it.
                        canUndo: activeHold == nil && (currentCard?.exercises.contains { $0.setsDone > 0 } ?? false),
                        canSkip: nextCard != nil,
                        onUndo: { if let currentCard { viewModel.undoLastSet(in: currentCard) } },
                        onSkip: { scroll(to: nextCard) }
                    )
                    .padding(.top, proxy.safeAreaInsets.top)
                    .padding(.horizontal, ParkTheme.margin)
                    .background(band.color)
                }
                // Over the pages, just below the header; touches pass through to the page.
                .overlay(alignment: .top) {
                    recordBanner
                        .padding(.top, proxy.safeAreaInsets.top + WorkoutHeader.height + ParkTheme.grid)
                        .padding(.horizontal, ParkTheme.margin)
                }
                // Two fields share one screen; past this size the Log button would leave the screen.
                // Only the pages are capped: the Plan and Reps sheets keep the full range.
                .dynamicTypeSize(...(isCompact ? DynamicTypeSize.xLarge : DynamicTypeSize.accessibility1))
                .environment(\.workoutCompact, isCompact)
                .ignoresSafeArea()
        }
        .background(ParkTheme.rubber.ignoresSafeArea())
        .background {
            // Status bar text follows the header band's text colour.
            CoverStatusBar(darkContent: band.station.hasDarkText)
        }
        .environment(\.colorScheme, .dark)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            viewModel.dropStaleRest(for: day)
            resumeRestActivity()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
            // A banner cut short by closing must not come back with the next workout.
            viewModel.clearRecordEvent()
            // Close and finish both leave here: no rest countdown stays on the Lock Screen.
            viewModel.endRestActivity()
            onClosed(healthRequest())
        }
        .task(id: viewModel.lastRecord) { await presentRecord() }
        .task { histories = viewModel.histories(for: WorkoutCard.makeCards(from: day.exercises), before: day.date) }
        .task(id: activeHold?.timer) { await playHoldCues(cards: cards) }
        .onChange(of: currentID) { old, _ in pageChanged(from: old) }
        .confirmationDialog("Discard this hold?", isPresented: isShowingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive, action: discardHold)
            Button("Keep holding", role: .cancel, action: keepHolding)
        }
        .sheet(isPresented: $isShowingPlan) {
            WorkoutPlanSheet(cards: cards, stations: stations, currentID: currentID) { id in
                withAnimation(pageAnimation) { currentID = id }
            }
        }
    }

    /// Paging motion for Skip, Plan and the auto-advance: no bounce, so the next page does not
    /// overshoot and show the page after it. None under Reduce Motion.
    private var pageAnimation: Animation? { reduceMotion ? nil : .smooth(duration: 0.45) }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// At or below the display corners of every supported iPhone (about 40 pt and up) and iPad,
    /// so a page at rest looks full-screen.
    private var pageCornerRadius: CGFloat { horizontalSizeClass == .regular ? 18 : 40 }

    // MARK: Record banner

    private var recordBanner: some View {
        ZStack {
            if let event = viewModel.lastRecord {
                RecordBanner(event: event)
                    .transition(reduceMotion ? .opacity : .offset(y: -24).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? ParkMotion.reducedFade : .smooth(duration: 0.3), value: viewModel.lastRecord)
        .allowsHitTesting(false)
    }

    /// Haptic and announcement for a new record, then the banner leaves. A newer record
    /// restarts this task, so it replaces the banner and gets the full time.
    private func presentRecord() async {
        guard let event = viewModel.lastRecord else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AccessibilityNotification.Announcement(RecordBanner.announcement(for: event)).post()
        try? await Task.sleep(for: RecordBanner.duration)
        // A newer record or an undo may have replaced this event; do not clear that one.
        guard !Task.isCancelled, viewModel.lastRecord == event else { return }
        viewModel.clearRecordEvent()
    }

    // MARK: Header band

    /// Band colour, header ink, highlighted segment and nearest station for the scroll position.
    private func headerBand(cards: [WorkoutCard], stations: [PersistentIdentifier: StationColor])
        -> (color: Color, ink: Color, index: Int, station: StationColor) {
        guard !cards.isEmpty else { return (ParkTheme.rubber, ParkTheme.chalk, 0, .steel) }
        let last = cards.count - 1
        let position = min(max(pagePosition, 0), CGFloat(last))
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, last)
        let fraction = position - CGFloat(lower)
        let from = stations[cards[lower].id] ?? .lime
        let to = stations[cards[upper].id] ?? .lime
        let nearest = fraction < 0.5 ? from : to
        return (from.fill.mix(with: to.fill, by: fraction), nearest.onFill,
                fraction < 0.5 ? lower : upper, nearest)
    }

    // MARK: Pages

    private func pageScroll(cards: [WorkoutCard], stations: [PersistentIdentifier: StationColor],
                            safeArea: EdgeInsets) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    let isLast = index == cards.count - 1
                    let next = isLast ? nil : cards[index + 1]
                    WorkoutCardPage(
                        card: card,
                        index: index,
                        cards: cards,
                        station: stations[card.id] ?? .lime,
                        nextStation: next.flatMap { stations[$0.id] },
                        history: histories[card.id] ?? .empty,
                        isCurrent: card.id == currentID,
                        safeArea: safeArea,
                        viewModel: viewModel,
                        timer: viewModel.restTimer,
                        hold: holds[card.id] ?? HoldTimer(),
                        onLog: { log(card: card, isLast: isLast, next: next, station: stations[card.id] ?? .lime) },
                        onStartHold: { startHold(card: card) },
                        onStopHold: { stopHold(card: card, isLast: isLast, next: next,
                                                station: stations[card.id] ?? .lime) },
                        onAdvance: { scroll(to: next) },
                        onFinish: {
                            finishedAt = Date()
                            dismiss()
                        },
                        onRestEnd: restEnded,
                        restPulse: restPulse
                    )
                    .containerRelativeFrame(.vertical)
                    // Each page is its own slide: rounded like the screen, and while it moves it
                    // shrinks and dims, so a rubber gap opens above and below it.
                    .clipShape(.rect(cornerRadius: pageCornerRadius, style: .continuous))
                    .scrollTransition(.interactive, axis: .vertical) { content, phase in
                        let progress = reduceMotion ? 0 : abs(phase.value)
                        return content
                            .scaleEffect(1 - 0.1 * progress)
                            .opacity(1 - 0.45 * progress)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentID)
        .scrollIndicators(.hidden)
        // The station colour must reach the screen edge; no dimmed band under the status bar.
        .scrollEdgeEffectHidden(true, for: .all)
    }

    // MARK: Actions

    private func log(card: WorkoutCard, isLast: Bool, next: WorkoutCard?, station: StationColor) {
        advanceIfCompleted(viewModel.logNextSet(in: card, isLastCard: isLast, nextCard: next, station: station),
                           card: card, next: next)
    }

    /// Moves to the next card shortly after the log that completed this one.
    private func advanceIfCompleted(_ outcome: LogOutcome, card: WorkoutCard, next: WorkoutCard?) {
        guard outcome == .logged(cardCompleted: true), let next else { return }
        let cardID = card.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            // Do not move if the athlete already moved away.
            guard currentID == cardID else { return }
            withAnimation(pageAnimation) { currentID = next.id }
        }
    }

    private func scroll(to card: WorkoutCard?) {
        guard let card else { return }
        withAnimation(pageAnimation) { currentID = card.id }
    }

    // MARK: Hold

    private enum PendingDiscard: Equatable {
        case close
        /// The athlete paged away from the holding card.
        case pageChange(from: PersistentIdentifier)
    }

    private var activeHold: (id: PersistentIdentifier, timer: HoldTimer)? {
        holds.first { $0.value.isActive }.map { ($0.key, $0.value) }
    }

    private var isShowingDiscard: Binding<Bool> {
        Binding(get: { pendingDiscard != nil }, set: { if !$0 { pendingDiscard = nil } })
    }

    private func startHold(card: WorkoutCard) {
        guard card.kind == .seconds, !card.isComplete else { return }
        var timer = HoldTimer()
        timer.start(at: Date())
        holds = [card.id: timer]
        // The workout screen keeps the screen awake for its whole life, holds included.
        HoldCues.shared.prepare()
    }

    /// Logs the seconds held so far (nothing during get-ready), then the usual post-log flow.
    private func stopHold(card: WorkoutCard, isLast: Bool, next: WorkoutCard?, station: StationColor) {
        let seconds = holds[card.id]?.holdElapsed(at: Date()) ?? 0
        holds[card.id] = nil
        advanceIfCompleted(viewModel.logHold(in: card, seconds: seconds, isLastCard: isLast,
                                             nextCard: next, station: station),
                           card: card, next: next)
    }

    /// No Plan sheet while a hold runs: its jump would need the discard dialog over the sheet.
    private func showPlan() {
        guard activeHold == nil else { return }
        isShowingPlan = true
    }

    /// The workout of this session for Apple Health; nil when no set was logged since opening.
    private func healthRequest() -> HealthWorkoutRequest? {
        // Sync or the merge pass can delete the open day; a destroyed model must not be read.
        guard !day.isDeleted, day.modelContext != nil else { return nil }
        return HealthWorkoutPlanner.request(
            dayDate: day.date,
            setLogTimes: day.exercises.flatMap(\.setLogs).map(\.loggedAt),
            openedAt: openedAt,
            finishedAt: finishedAt,
            start: viewModel.workoutStart(for: day, openedAt: openedAt)
        )
    }

    private func requestClose() {
        if let active = activeHold, active.timer.needsDiscardConfirmation(at: Date()) {
            pendingDiscard = .close
        } else {
            holds = [:]
            dismiss()
        }
    }

    /// Leaving a holding card cancels its hold without logging; a hold of 3 s or more asks first.
    private func pageChanged(from old: PersistentIdentifier?) {
        guard let old, old != currentID, let timer = holds[old], timer.isActive else { return }
        if timer.needsDiscardConfirmation(at: Date()) {
            pendingDiscard = .pageChange(from: old)
        } else {
            holds[old] = nil
        }
    }

    private func discardHold() {
        let pending = pendingDiscard
        pendingDiscard = nil
        holds = [:]
        if pending == .close { dismiss() }
    }

    private func keepHolding() {
        let pending = pendingDiscard
        pendingDiscard = nil
        if case .pageChange(let from) = pending {
            withAnimation(pageAnimation) { currentID = from }
        }
    }

    /// Plays the hold cues from the start date, polling 10 times a second, so a cue never
    /// depends on which views redraw.
    private func playHoldCues(cards: [WorkoutCard]) async {
        guard let active = activeHold,
              let target = cards.first(where: { $0.id == active.id })?.currentStep?.target else { return }
        var lastSecond: Int?
        while !Task.isCancelled {
            if let second = active.timer.cueSecond(at: Date()), second != lastSecond {
                lastSecond = second
                if let cue = HoldTimer.cue(forSecond: second, target: target) {
                    HoldCues.shared.play(cue)
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Reopening the workout while a rest runs restores the Lock Screen countdown
    /// (closing the workout ended it), with the current card's next step.
    private func resumeRestActivity() {
        let (cards, stations) = Stations.cardsWithColors(for: day.exercises)
        guard let index = cards.firstIndex(where: { $0.id == currentID }) else { return }
        let card = cards[index]
        let next = cards.indices.contains(index + 1) ? cards[index + 1] : nil
        viewModel.resumeRestActivity(card: card, nextCard: next, station: stations[card.id] ?? .lime)
    }

    /// Fires the "Go" haptic once for each rest end.
    private func restEnded() {
        guard let endsAt = viewModel.restTimer.endsAt, hapticFiredFor != endsAt else { return }
        hapticFiredFor = endsAt
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        restPulse += 1
    }
}

// MARK: - Compact layout

/// Short screens (iPhone SE, 8 Plus) get a compact page so both fields fit one screen.
enum WorkoutLayout {
    /// Full screen height in points below which pages use the compact layout.
    static let compactHeight: CGFloat = 750
}

extension EnvironmentValues {
    /// True on short screens: smaller rail, ring, title, gaps and buttons on workout pages.
    @Entry var workoutCompact: Bool = false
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
            configurations: .init(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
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

    /// Two earlier days with Pull-ups ladders (1 → 4 last time, 1 → 5 best) and Dips.
    static func addHistory(in context: ModelContext) {
        let calendar = Calendar.current
        for (daysAgo, ladderTop) in [(2, 4), (5, 5)] {
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: Date()))!
            let past = TrainingDay(date: date)
            context.insert(past)
            let group = UUID()
            var exercises: [TrainingExercise] = []
            for rung in 1...5 {
                let ex = TrainingExercise(name: "Pull-ups", order: rung - 1, sets: 1, reps: rung, rest: 120,
                                          setsDone: rung <= ladderTop ? 1 : 0, trainingDay: past, type: .ladder)
                ex.ladderGroupID = group
                exercises.append(ex)
            }
            exercises.append(TrainingExercise(name: "Dips", order: 5, sets: 3, reps: 10, rest: 90,
                                              setsDone: 3, trainingDay: past, type: .dynamic))
            exercises.forEach(context.insert)
            past.exercises = exercises
        }
    }

    /// A rest timer that has `left` seconds of `total` remaining (negative = expired).
    static func viewModel(context: ModelContext, restLeft: Int? = nil, restTotal: Int = 120,
                          suite: String) -> WorkoutViewModel {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let elapsed = TimeInterval(restTotal - (restLeft ?? 0))
        let timer = RestTimer(defaults: defaults, notifier: PreviewRestNotifier(),
                              now: { Date().addingTimeInterval(-elapsed) })
        if restLeft != nil { timer.start(seconds: restTotal, exerciseName: "Preview", dayKey: DayKey.string(for: Date())) }
        return WorkoutViewModel(repository: TrainingRepository(context: context), restTimer: timer)
    }
}

#Preview("Ladder, rungs 1–3 done, rest 0:48") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    WorkoutPreviewData.addHistory(in: context)
    let day = WorkoutPreviewData.day(in: context, ladderDone: 3)
    let vm = WorkoutPreviewData.viewModel(context: context, restLeft: 48, suite: "preview.workout.ladder")
    return WorkoutScreen(day: day, viewModel: vm)
        .modelContainer(container)
}

#Preview("Reps card complete") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    WorkoutPreviewData.addHistory(in: context)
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
#Preview("No history yet") {
    let container = WorkoutPreviewData.container()
    let context = container.mainContext
    let day = WorkoutPreviewData.day(in: context, ladderDone: 1)
    let vm = WorkoutPreviewData.viewModel(context: context, suite: "preview.workout.noHistory")
    return WorkoutScreen(day: day, viewModel: vm)
        .modelContainer(container)
}
#endif
