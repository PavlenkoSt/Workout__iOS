import XCTest
@testable import Workout__iOS

@MainActor
final class RecordDetectorTests: XCTestCase {
    private func check(_ value: Int, _ earlier: [Int], _ stored: Int?,
                       priorDay: Bool = true) -> RecordOutcome {
        RecordDetector.check(value: value, earlierValues: earlier,
                             hasPriorDayHistory: priorDay, storedRecord: stored)
    }

    func testFirstEverValue() {
        XCTAssertEqual(check(10, [], nil), .first)
    }

    func testOnlyTodaysSetsAreStillFirst() {
        XCTAssertEqual(check(10, [8, 9], nil, priorDay: false), .first)
    }

    func testStoredRecordComparesWithoutPriorDays() {
        XCTAssertEqual(check(10, [8], 9, priorDay: false), .newRecord(previousBest: 9))
        XCTAssertEqual(check(10, [11], 9, priorDay: false), .none)
    }

    func testBeatsEarlierSets() {
        XCTAssertEqual(check(10, [8, 9], nil), .newRecord(previousBest: 9))
    }

    func testEqualIsNotARecord() {
        XCTAssertEqual(check(9, [8, 9], nil), .none)
    }

    func testStoredRecordAboveValue() {
        XCTAssertEqual(check(12, [8], 15), .none)
    }

    func testBeatsStoredRecord() {
        XCTAssertEqual(check(16, [8], 15), .newRecord(previousBest: 15))
    }

    func testStoredManualRecordCountsAsHistory() {
        XCTAssertEqual(check(5, [], 3), .newRecord(previousBest: 3))
    }

    func testNormalizedName() {
        XCTAssertEqual(RecordDetector.normalized("  Pull-Ups \n"), "pull-ups")
    }
}
