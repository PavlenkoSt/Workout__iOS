import XCTest
@testable import Workout__iOS

@MainActor
final class HoldTimerTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func started() -> HoldTimer {
        var timer = HoldTimer()
        timer.start(at: t0)
        return timer
    }

    func testIdleBeforeStart() {
        let timer = HoldTimer()
        XCTAssertNil(timer.startedAt)
        XCTAssertEqual(timer.phase(at: t0), .idle)
        XCTAssertEqual(timer.getReadyRemaining(at: t0), 0)
        XCTAssertEqual(timer.holdElapsed(at: t0), 0)
    }

    func testGetReadyCountsDown() {
        let timer = started()
        XCTAssertEqual(timer.phase(at: t0 + 1), .getReady)
        XCTAssertEqual(timer.getReadyRemaining(at: t0), 3)
        XCTAssertEqual(timer.getReadyRemaining(at: t0 + 1), 2)
        XCTAssertEqual(timer.getReadyRemaining(at: t0 + 2.5), 1)
        XCTAssertEqual(timer.holdElapsed(at: t0 + 2), 0)
    }

    func testHoldCountsWholeSecondsAfterGetReady() {
        let timer = started()
        XCTAssertEqual(timer.phase(at: t0 + 3), .holding)
        XCTAssertEqual(timer.getReadyRemaining(at: t0 + 3), 0)
        XCTAssertEqual(timer.holdElapsed(at: t0 + 3), 0)
        XCTAssertEqual(timer.holdElapsed(at: t0 + 3 + 44.9), 44)
    }

    func testResetReturnsToIdle() {
        var timer = started()
        timer.reset()
        XCTAssertEqual(timer.phase(at: t0 + 10), .idle)
        XCTAssertEqual(timer.holdElapsed(at: t0 + 10), 0)
    }
}
