import XCTest
@testable import Workout__iOS

final class FakeNotifier: RestNotifying {
    var scheduled: [Date] = []
    var names: [String] = []
    var cancelCount = 0
    func schedule(at date: Date, exerciseName: String) {
        scheduled.append(date)
        names.append(exerciseName)
    }
    func cancel() { cancelCount += 1 }
}

@MainActor
final class RestTimerTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 1_000)
    private var defaults: UserDefaults!
    private var notifier: FakeNotifier!

    override func setUp() {
        super.setUp()
        clock = Date(timeIntervalSince1970: 1_000)
        defaults = UserDefaults(suiteName: UUID().uuidString)!
        notifier = FakeNotifier()
    }

    private func makeTimer() -> RestTimer {
        RestTimer(defaults: defaults, notifier: notifier, now: { [unowned self] in self.clock })
    }

    func testStartSetsEndAndSchedulesNotification() {
        let timer = makeTimer()
        timer.start(seconds: 120, exerciseName: "Squat")
        XCTAssertEqual(timer.remaining(at: clock), 120)
        XCTAssertEqual(notifier.scheduled, [clock.addingTimeInterval(120)])
        XCTAssertEqual(notifier.names, ["Squat"])
    }

    func testRemainingCountsDownAndClampsAtZero() {
        let timer = makeTimer()
        timer.start(seconds: 120, exerciseName: "Squat")
        XCTAssertEqual(timer.remaining(at: clock.addingTimeInterval(47.2)), 73)
        XCTAssertEqual(timer.remaining(at: clock.addingTimeInterval(500)), 0)
        XCTAssertFalse(timer.isRunning(at: clock.addingTimeInterval(500)))
        XCTAssertTrue(timer.isRunning(at: clock))
    }

    func testStateSurvivesRelaunch() {
        let a = makeTimer()
        a.start(seconds: 90, exerciseName: "Squat")
        let b = makeTimer()
        XCTAssertEqual(b.remaining(at: clock.addingTimeInterval(30)), 60)
        XCTAssertEqual(b.duration, 90)
    }

    func testAddTimeExtendsAndReschedules() {
        let timer = makeTimer()
        timer.start(seconds: 60, exerciseName: "Squat")
        timer.addTime(15)
        XCTAssertEqual(timer.remaining(at: clock), 75)
        XCTAssertEqual(timer.duration, 75)
        XCTAssertEqual(notifier.scheduled.last, clock.addingTimeInterval(75))
        XCTAssertEqual(notifier.names.last, "Squat")
    }

    func testAddTimeAfterRelaunchKeepsExerciseName() {
        let a = makeTimer()
        a.start(seconds: 90, exerciseName: "Dips")
        let b = makeTimer()
        b.addTime(15)
        XCTAssertEqual(notifier.names.last, "Dips")
        XCTAssertEqual(notifier.scheduled.last, clock.addingTimeInterval(105))
    }

    func testAddTimeWhenNotRunningIsNoOp() {
        let timer = makeTimer()
        timer.addTime(15)
        XCTAssertNil(timer.endsAt)
        XCTAssertTrue(notifier.scheduled.isEmpty)
    }

    func testStopClearsAndCancels() {
        let timer = makeTimer()
        timer.start(seconds: 60, exerciseName: "Squat")
        let cancelsBefore = notifier.cancelCount
        timer.stop()
        XCTAssertNil(timer.endsAt)
        XCTAssertNil(defaults.object(forKey: "restTimer.endsAt"))
        XCTAssertNil(defaults.object(forKey: "restTimer.duration"))
        XCTAssertEqual(notifier.cancelCount, cancelsBefore + 1)
    }

    func testStartWithZeroSecondsStops() {
        let timer = makeTimer()
        timer.start(seconds: 0, exerciseName: "Squat")
        XCTAssertNil(timer.endsAt)
        XCTAssertEqual(notifier.cancelCount, 1)
        XCTAssertTrue(notifier.scheduled.isEmpty)
    }
}
