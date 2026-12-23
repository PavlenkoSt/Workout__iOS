import XCTest
import SwiftData
@testable import Workout__iOS

@MainActor
final class ProgressSuggestionTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try TestModelContainer.make()
    }

    private func day(_ daysAgo: Int) -> TrainingDay {
        let d = TrainingDay(date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date().startOfDay)!)
        ctx.insert(d)
        return d
    }

    private func add(_ d: TrainingDay, _ name: String = "Dips", order: Int = 0, sets: Int = 3, reps: Int = 10,
                     done: Int = 0, logs: [Int] = [], type: ExerciseType = .dynamic, group: UUID? = nil) {
        let ex = TrainingExercise(name: name, order: order, sets: sets, reps: reps, rest: 60,
                                  setsDone: done, trainingDay: d, type: type)
        ex.ladderGroupID = group
        ctx.insert(ex)
        for (i, v) in logs.enumerated() {
            ctx.insert(SetLog(index: i, value: v, loggedAt: Date(), exercise: ex))
        }
    }

    /// `doneCount` nil means every rung is done.
    private func ladder(_ d: TrainingDay, _ rungs: [Int], doneCount: Int? = nil, name: String = "Pull-ups",
                        order: Int = 0) {
        let g = UUID()
        for (i, r) in rungs.enumerated() {
            add(d, name, order: order + i, sets: 1, reps: r, done: i < (doneCount ?? rungs.count) ? 1 : 0, group: g)
        }
    }

    private func cards(_ d: TrainingDay) -> [WorkoutCard] { WorkoutCard.makeCards(from: d.exercises) }

    /// `past` is newest first.
    private func suggestion(_ current: TrainingDay, _ past: [TrainingDay]) -> ProgressSuggestion? {
        ProgressSuggestion.make(for: cards(current)[0], pastCards: past.map(cards))
    }

    private func ladderSuggestion(past: [Int], current: [Int]) -> ProgressSuggestion? {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        ladder(d0, current, doneCount: 0)
        ladder(d1, past)
        ladder(d2, past)
        return suggestion(d0, [d1, d2])
    }

    func test_ladder_twoCleanSamePlan_suggestsOneMoreRung() {
        let s = ladderSuggestion(past: [1, 2, 3, 4, 5], current: [1, 2, 3, 4, 5])
        XCTAssertEqual(s, .ladder(from: 1, to: 6, step: 1))
        XCTAssertEqual(s?.chipText, "Try 1→6")
    }

    func test_ladder_step2() {
        let s = ladderSuggestion(past: [2, 4, 6, 8, 10], current: [2, 4, 6, 8, 10])
        XCTAssertEqual(s, .ladder(from: 2, to: 12, step: 2))
    }

    func test_ladder_singleRung_stepsByOne() {
        XCTAssertEqual(ladderSuggestion(past: [5], current: [5]), .ladder(from: 5, to: 6, step: 1))
    }

    func test_reps_twoClean_suggestsPlusOne() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0)
        add(d1, done: 3, logs: [10, 10, 10])
        add(d2, done: 3, logs: [10, 10, 10])
        let s = suggestion(d0, [d1, d2])
        XCTAssertEqual(s, .reps(11))
        XCTAssertEqual(s?.chipText, "Try 11 reps")
    }

    private func holdSuggestion(newestLogs: [Int]) -> ProgressSuggestion? {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, "Plank", reps: 30, type: .staticType)
        add(d1, "Plank", reps: 30, done: 3, logs: newestLogs, type: .staticType)
        add(d2, "Plank", reps: 30, done: 3, logs: [30, 30, 30], type: .staticType)
        return suggestion(d0, [d1, d2])
    }

    func test_hold_twoClean_suggestsPlusFive() {
        let s = holdSuggestion(newestLogs: [30, 32, 31])
        XCTAssertEqual(s, .hold(seconds: 35))
        XCTAssertEqual(s?.chipText, "Try 35 s")
    }

    func test_hold_shortHold_notClean() {
        XCTAssertNil(holdSuggestion(newestLogs: [30, 25, 31]))
    }

    func test_onlyOneSession_nil() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0)
        add(d1, done: 3)
        add(d2, "Squats", done: 3)
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_newestPartial_nil_evenIfOlderPairClean() {
        let d0 = day(0), d1 = day(1), d2 = day(2), d3 = day(3)
        add(d0)
        add(d1, done: 2)
        add(d2, done: 3)
        add(d3, done: 3)
        XCTAssertNil(suggestion(d0, [d1, d2, d3]))
    }

    func test_olderPartial_nil() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0)
        add(d1, done: 3)
        add(d2, done: 2)
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_daysWithoutMatchingCard_areSkipped() {
        let d0 = day(0), d1 = day(1), d2 = day(2), d3 = day(3)
        add(d0)
        add(d1, done: 3)
        add(d2, "Squats", done: 0)
        add(d3, done: 3)
        XCTAssertEqual(suggestion(d0, [d1, d2, d3]), .reps(11))
    }

    func test_planChanged_nil() {
        XCTAssertNil(ladderSuggestion(past: [1, 2, 3, 4, 5], current: [1, 2, 3, 4, 5, 6]))

        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, reps: 12)
        add(d1, reps: 10, done: 3)
        add(d2, reps: 10, done: 3)
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_setCountChanged_nil() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, sets: 4)
        add(d1, sets: 3, done: 3)
        add(d2, sets: 3, done: 3)
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_olderPlanDiffers_nil() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0)
        add(d1, done: 3)
        add(d2, reps: 9, done: 3)
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_sameDayTwoCards_countsFirstOnly() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0)
        add(d1, order: 0, done: 3)
        add(d1, order: 1, done: 1)
        add(d2, done: 3)
        XCTAssertEqual(suggestion(d0, [d1, d2]), .reps(11))
    }

    func test_sameDayTwoCards_countAsOneSession() {
        let d0 = day(0), d1 = day(1)
        add(d0)
        add(d1, order: 0, done: 3)
        add(d1, order: 1, done: 3)
        XCTAssertNil(suggestion(d0, [d1]))
    }

    func test_session_nil() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        for (d, done) in [(d0, 0), (d1, 1), (d2, 1)] {
            add(d, "Warmup", sets: 1, reps: 1, done: done, type: .warmup)
        }
        XCTAssertNil(suggestion(d0, [d1, d2]))
    }

    func test_descendingLadder_nil() {
        XCTAssertNil(ladderSuggestion(past: [5, 4, 3], current: [5, 4, 3]))
    }

    func test_pyramidLadder_nil() {
        XCTAssertNil(ladderSuggestion(past: [1, 2, 3, 2, 1], current: [1, 2, 3, 2, 1]))
    }

    func test_differentName_ignored() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, "pull-ups")
        add(d1, " Pull-ups ", done: 3)
        add(d2, "PULL-UPS", done: 3)
        XCTAssertEqual(suggestion(d0, [d1, d2]), .reps(11))

        let d3 = day(3), d4 = day(4)
        add(d3, "Chin-ups", done: 3)
        add(d4, "Chin-ups", done: 3)
        XCTAssertNil(suggestion(d0, [d3, d4]))
    }

    func test_legacyDoneWithoutLogs_countsClean() {
        let d0 = day(0), d1 = day(1), d2 = day(2)
        add(d0, "Plank", reps: 30, type: .staticType)
        add(d1, "Plank", reps: 30, done: 3, logs: [31], type: .staticType)
        add(d2, "Plank", reps: 30, done: 3, type: .staticType)
        XCTAssertEqual(suggestion(d0, [d1, d2]), .hold(seconds: 35))
    }

    /// VoiceOver says "1 to 6", not "1 right arrow 6"; the chip still shows "1→6".
    func test_spokenValue() {
        XCTAssertEqual(ProgressSuggestion.ladder(from: 1, to: 6, step: 1).spokenValue, "1 to 6")
        XCTAssertEqual(ProgressSuggestion.reps(11).spokenValue, "11 reps")
        XCTAssertEqual(ProgressSuggestion.hold(seconds: 35).spokenValue, "35 s")
    }

    func test_accessibilityValue() {
        XCTAssertEqual(ProgressSuggestion.ladder(from: 1, to: 6, step: 1).accessibilityValue, "1→6")
        XCTAssertEqual(ProgressSuggestion.reps(11).accessibilityValue, "11 reps")
        XCTAssertEqual(ProgressSuggestion.hold(seconds: 35).accessibilityValue, "35 s")
    }
}
