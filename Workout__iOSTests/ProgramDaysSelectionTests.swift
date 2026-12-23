import XCTest
@testable import Workout__iOS

@MainActor
final class ProgramDaysSelectionTests: XCTestCase {
    // MARK: - Default weekdays (1 = Monday … 7 = Sunday)

    func test_defaultWeekdays_three_isMonWedFri() {
        XCTAssertEqual(ProgramDaysSelection.defaultWeekdays(daysPerWeek: 3), [1, 3, 5])
    }

    func test_defaultWeekdays_two_isTueFri() {
        XCTAssertEqual(ProgramDaysSelection.defaultWeekdays(daysPerWeek: 2), [2, 5])
    }

    func test_defaultWeekdays_four_isMonTueThuFri() {
        XCTAssertEqual(ProgramDaysSelection.defaultWeekdays(daysPerWeek: 4), [1, 2, 4, 5])
    }

    func test_defaultWeekdays_alwaysHasTheRequestedCount() {
        for days in 1...7 {
            let weekdays = ProgramDaysSelection.defaultWeekdays(daysPerWeek: days)
            XCTAssertEqual(weekdays.count, days, "days per week \(days)")
            XCTAssertTrue(weekdays.isSubset(of: 1...7))
        }
    }

    // MARK: - Validity

    func test_isValid_onlyForTheExactCount() {
        XCTAssertTrue(ProgramDaysSelection.isValid([1, 3, 5], daysPerWeek: 3))
        XCTAssertFalse(ProgramDaysSelection.isValid([1, 3], daysPerWeek: 3))
        XCTAssertFalse(ProgramDaysSelection.isValid([1, 3, 5, 7], daysPerWeek: 3))
        XCTAssertFalse(ProgramDaysSelection.isValid([], daysPerWeek: 3))
        XCTAssertTrue(ProgramDaysSelection.isValid([2, 5], daysPerWeek: 2))
    }

    func test_isValid_ignoresDaysOutsideTheWeek() {
        XCTAssertFalse(ProgramDaysSelection.isValid([1, 3, 9], daysPerWeek: 3))
    }

    // MARK: - Existing-plan note

    func test_note_nilWithoutPlannedDays() {
        XCTAssertNil(ProgramDaysSelection.note(daysWithPlan: 0))
    }

    func test_note_oneDay_singular() {
        XCTAssertEqual(ProgramDaysSelection.note(daysWithPlan: 1),
                       "1 day already has a plan. The program is added after it.")
    }

    func test_note_twoDays_plural() {
        XCTAssertEqual(ProgramDaysSelection.note(daysWithPlan: 2),
                       "2 days already have a plan. The program is added after it.")
    }

    // MARK: - Texts

    func test_subtitle_namesTheCount() {
        XCTAssertEqual(ProgramDaysSelection.subtitle(daysPerWeek: 3),
                       "Pick 3 days. You can move a day later.")
    }

    func test_startTitle_countsWorkouts() {
        XCTAssertEqual(ProgramDaysSelection.startTitle(sessionCount: 18), "Start · 18 workouts")
        XCTAssertEqual(ProgramDaysSelection.startTitle(sessionCount: 1), "Start · 1 workout")
    }

    func test_replaceQuestion() {
        XCTAssertEqual(ProgramDaysSelection.replaceQuestion(current: "First pull-up", new: "Push-up builder"),
                       "Stop First pull-up and start Push-up builder?")
    }

    func test_dateText_todayAndLater() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!
        let later = calendar.date(from: DateComponents(year: 2027, month: 2, day: 1))!
        XCTAssertEqual(ProgramDaysSelection.dateText(now, now: now, calendar: calendar), "Today, Wed 23")
        XCTAssertEqual(ProgramDaysSelection.dateText(later, now: now, calendar: calendar), "Mon 1 Feb")
    }

    func test_weekdayTitles_mondayFirst() {
        XCTAssertEqual(ProgramDaysSelection.weekdayTitles.map(\.weekday), Array(1...7))
        XCTAssertEqual(ProgramDaysSelection.weekdayTitles.map(\.title),
                       ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
    }
}

@MainActor
final class PlanExerciseTextTests: XCTestCase {
    func test_structureLine_homeRowStyle() {
        XCTAssertEqual(PlanExerciseText.structureLine(.reps("Push-ups", 4, 15, rest: 60)), "4 × 15 · rest 60 s")
        XCTAssertEqual(PlanExerciseText.structureLine(.hold("Dead hang", 3, 20, rest: 60)), "3 × 20 s · rest 60 s")
        XCTAssertEqual(PlanExerciseText.structureLine(.reps("Push-ups", 4, 15, rest: 0)), "4 × 15")
        XCTAssertEqual(PlanExerciseText.structureLine(.ladder("Pull-ups", from: 1, to: 5, rest: 90)), "Ladder 1 → 5")
        XCTAssertEqual(PlanExerciseText.structureLine(.ladder("Pull-ups", from: 1, to: 3, rest: 60, count: 3)),
                       "3 × ladder 1 → 3")
        XCTAssertEqual(PlanExerciseText.structureLine(.session("Wrist prep", .flexibilitySession)), "Session")
    }

    func test_blockSummary_joinsShortForms() {
        let block = ProgramCatalog.program(id: "first-pull-up")!.blocks[0]
        XCTAssertEqual(PlanExerciseText.summary(block.exercises),
                       "Dead hang 3 × 20 s, Scapular pull-ups 3 × 8, Negative pull-ups 3 × 3, Australian rows 3 × 8")
    }

    func test_blockSummary_laddersAndSessions() {
        let exercises: [PlanExercise] = [
            .session("Wrist prep", .flexibilitySession),
            .ladder("Pull-ups", from: 1, to: 2, rest: 90),
            .ladder("Pull-ups", from: 1, to: 3, rest: 60, count: 3),
        ]
        XCTAssertEqual(PlanExerciseText.summary(exercises),
                       "Wrist prep, Pull-ups ladder 1 → 2, Pull-ups 3 × ladder 1 → 3")
    }

    func test_rows_warmupFirst_andStationsLikeHome() {
        let street = ProgramCatalog.workout(id: "street-classic")!
        let rows = PlanExerciseText.rows(for: street.exercises, includeWarmup: true)
        XCTAssertEqual(rows.map(\.title), ["Warm-up", "Pull-ups", "Dips", "Push-ups", "Hanging knee raises"])
        XCTAssertEqual(rows.map(\.line), ["Session", "Ladder 1 → 5", "Ladder 1 → 8", "4 × 15 · rest 60 s",
                                          "3 × 12 · rest 60 s"])
        XCTAssertEqual(rows.map(\.station), [.steel, .lime, .orange, .green, .lime])
        XCTAssertEqual(rows.map(\.icon), [.warmup, .ladder, .ladder, .reps, .reps])
    }
}
