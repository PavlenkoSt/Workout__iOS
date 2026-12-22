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

    func testIsActiveOnlyAfterStart() {
        XCTAssertFalse(HoldTimer().isActive)
        XCTAssertTrue(started().isActive)
    }

    func testCueSecondCountsDownThenUp() {
        let timer = started()
        XCTAssertNil(HoldTimer().cueSecond(at: t0))
        XCTAssertEqual(timer.cueSecond(at: t0), -3)
        XCTAssertEqual(timer.cueSecond(at: t0 + 1.2), -2)
        XCTAssertEqual(timer.cueSecond(at: t0 + 2.9), -1)
        XCTAssertEqual(timer.cueSecond(at: t0 + 3), 0)
        XCTAssertEqual(timer.cueSecond(at: t0 + 3 + 12.4), 12)
    }

    func testCuesTickInGetReadyAndAtGo() {
        XCTAssertEqual(HoldTimer.cue(forSecond: -3, target: 45), .tick)
        XCTAssertEqual(HoldTimer.cue(forSecond: -1, target: 45), .tick)
        XCTAssertEqual(HoldTimer.cue(forSecond: 0, target: 45), .tick)
    }

    func testCuesWarnTheLastThreeSecondsThenReachTarget() {
        XCTAssertNil(HoldTimer.cue(forSecond: 41, target: 45))
        XCTAssertEqual(HoldTimer.cue(forSecond: 42, target: 45), .targetSoon)
        XCTAssertEqual(HoldTimer.cue(forSecond: 44, target: 45), .targetSoon)
        XCTAssertEqual(HoldTimer.cue(forSecond: 45, target: 45), .targetReached)
        XCTAssertNil(HoldTimer.cue(forSecond: 46, target: 45))
        XCTAssertNil(HoldTimer.cue(forSecond: 90, target: 45))
    }

    func testShortTargetWarnsOnlyAfterGo() {
        XCTAssertEqual(HoldTimer.cue(forSecond: 0, target: 2), .tick)
        XCTAssertEqual(HoldTimer.cue(forSecond: 1, target: 2), .targetSoon)
        XCTAssertEqual(HoldTimer.cue(forSecond: 2, target: 2), .targetReached)
    }

    func testDiscardNeedsConfirmationFromThreeHeldSeconds() {
        let timer = started()
        XCTAssertFalse(HoldTimer().needsDiscardConfirmation(at: t0 + 100))
        XCTAssertFalse(timer.needsDiscardConfirmation(at: t0 + 2))
        XCTAssertFalse(timer.needsDiscardConfirmation(at: t0 + 3 + 2.9))
        XCTAssertTrue(timer.needsDiscardConfirmation(at: t0 + 3 + 3))
    }
}
