import SwiftData
import XCTest
@testable import Workout__iOS

@MainActor
final class TrainingDayDisplayTests: XCTestCase {
    private var container: ModelContainer!
    private var ctx: ModelContext { container.mainContext }
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private let date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20))!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try TestModelContainer.make()
    }

    private func addDay(createdAt offset: TimeInterval, exercises: Int = 0) -> TrainingDay {
        let day = TrainingDay(date: date)
        day.createdAt = t0.addingTimeInterval(offset)
        ctx.insert(day)
        for order in 0..<exercises {
            ctx.insert(TrainingExercise(name: "Dips", order: order, sets: 3, reps: 10, rest: 90,
                                        setsDone: 0, trainingDay: day, type: .dynamic))
        }
        return day
    }

    func test_emptyList_isNil() {
        XCTAssertNil(TrainingDay.displayDay(among: []))
    }

    func test_earliestCreatedWins_evenWhenEmpty() {
        // The merger's survivor order: an earlier empty day keeps the later day's exercises.
        let empty = addDay(createdAt: 0)
        let full = addDay(createdAt: 60, exercises: 2)

        XCTAssertTrue(TrainingDay.displayDay(among: [empty, full]) === empty)
        XCTAssertTrue(TrainingDay.displayDay(among: [full, empty]) === empty)
    }

    func test_equalCreatedAt_prefersTheDayWithExercises() {
        let empty = addDay(createdAt: 0)
        let full = addDay(createdAt: 0, exercises: 2)

        XCTAssertTrue(TrainingDay.displayDay(among: [empty, full]) === full)
        XCTAssertTrue(TrainingDay.displayDay(among: [full, empty]) === full)
    }

    func test_twoNonEmpty_earliestCreatedWins() {
        let later = addDay(createdAt: 60, exercises: 1)
        let earlier = addDay(createdAt: 0, exercises: 1)

        XCTAssertTrue(TrainingDay.displayDay(among: [later, earlier]) === earlier)
    }

    func test_allEmpty_earliestCreatedWins() {
        let later = addDay(createdAt: 60)
        let earlier = addDay(createdAt: 0)

        XCTAssertTrue(TrainingDay.displayDay(among: [later, earlier]) === earlier)
    }

    func test_weekMarks_duplicateDate_usesTheDisplayDay() {
        let empty = addDay(createdAt: 60)
        let full = addDay(createdAt: 0, exercises: 1)
        let today = date.addingTimeInterval(3600)

        let marks = HomeSummary.dayMarks(for: [full, empty], today: today)

        XCTAssertEqual(marks.count, 1)
        XCTAssertEqual(marks[date], HomeSummary.dayMark(for: full, today: today))
        XCTAssertNotNil(marks[date])
    }

    private final class FakeMarkers: EmptyDayMarkers {
        var emptyLoserSince: [String: Date] = [:]
    }

    /// The day Home shows is the day `StoreMerger` keeps: after a merge it holds every exercise.
    func test_displayDay_isTheMergerSurvivor() throws {
        let cases: [[(offset: TimeInterval, exercises: Int)]] = [
            [(60, 2), (0, 0)],          // earlier empty day survives
            [(0, 0), (0, 3)],           // equal createdAt: non-empty survives
            [(120, 1), (60, 2), (0, 1)],
        ]
        for (index, spec) in cases.enumerated() {
            container = try TestModelContainer.make()
            let days = spec.map { addDay(createdAt: $0.offset, exercises: $0.exercises) }
            let total = spec.map(\.exercises).reduce(0, +)
            let shown = try XCTUnwrap(TrainingDay.displayDay(among: days))
            XCTAssertTrue(StoreMerger.rankedDays(days).first?.day === shown, "case \(index)")

            try ctx.save()
            _ = try StoreMerger.run(in: ctx, markers: FakeMarkers(), now: t0)

            XCTAssertEqual(shown.exercises.count, total, "case \(index)")
            XCTAssertTrue(TrainingDay.displayDay(among: days) === shown, "case \(index)")
        }
    }
}
