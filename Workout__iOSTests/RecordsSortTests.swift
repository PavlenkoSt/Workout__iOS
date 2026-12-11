import XCTest
@testable import Workout__iOS

@MainActor
final class RecordsSortTests: XCTestCase {
    private func day(_ offset: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(offset) * 86_400)
    }

    private var records: [RecordModel] {
        [
            RecordModel(exercise: "Pull ups", count: 10, unit: .reps, date: day(2)),
            RecordModel(exercise: "Dips", count: 30, unit: .reps, date: day(3)),
            RecordModel(exercise: "Squats", count: 20, unit: .reps, date: day(1)),
        ]
    }

    func testExerciseAscending() {
        let sort = RecordsSorting(field: .exercise, order: .asc)
        XCTAssertEqual(RecordsSorting.sorted(records, by: sort).map(\.exercise), ["Dips", "Pull ups", "Squats"])
    }

    func testExerciseDescending() {
        let sort = RecordsSorting(field: .exercise, order: .desc)
        XCTAssertEqual(RecordsSorting.sorted(records, by: sort).map(\.exercise), ["Squats", "Pull ups", "Dips"])
    }

    func testCountDescending() {
        let sort = RecordsSorting(field: .count, order: .desc)
        XCTAssertEqual(RecordsSorting.sorted(records, by: sort).map(\.count), [30, 20, 10])
    }

    func testDateDescending() {
        let sort = RecordsSorting(field: .date, order: .desc)
        XCTAssertEqual(RecordsSorting.sorted(records, by: sort).map(\.exercise), ["Dips", "Pull ups", "Squats"])
    }

    func testToggledSameFieldFlipsOrder() {
        let sort = RecordsSorting(field: .date, order: .desc)
        XCTAssertEqual(sort.toggled(field: .date), RecordsSorting(field: .date, order: .asc))
        XCTAssertEqual(sort.toggled(field: .date).toggled(field: .date), sort)
    }

    func testToggledNewFieldStartsDescending() {
        let sort = RecordsSorting(field: .date, order: .asc)
        XCTAssertEqual(sort.toggled(field: .exercise), RecordsSorting(field: .exercise, order: .desc))
    }
}
