import XCTest
@testable import Workout__iOS

@MainActor
final class HealthExportCoordinatorTests: XCTestCase {
    private let request = HealthWorkoutRequest(dayKey: "2026-03-05",
                                               start: Date(timeIntervalSince1970: 1_000_000),
                                               end: Date(timeIntervalSince1970: 1_000_600))
    private let laterRequest = HealthWorkoutRequest(dayKey: "2026-03-05",
                                                    start: Date(timeIntervalSince1970: 1_000_000),
                                                    end: Date(timeIntervalSince1970: 1_001_200))
    private let store = FakeHealthStore()
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "test.health.\(name)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeCoordinator() -> HealthExportCoordinator {
        HealthExportCoordinator(store: store, defaults: defaults)
    }

    func test_firstClose_undecided_offersConnectAndKeepsPending() async {
        let coordinator = makeCoordinator()

        coordinator.workoutClosed(request)
        await coordinator.waitForExports()

        XCTAssertEqual(coordinator.choice, .undecided)
        XCTAssertTrue(coordinator.isOfferingConnect)
        XCTAssertEqual(coordinator.pendingRequest, request)
        XCTAssertEqual(store.calls, [])
    }

    func test_nilRequest_doesNothing() async {
        let coordinator = makeCoordinator()

        coordinator.workoutClosed(nil)
        await coordinator.waitForExports()

        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertNil(coordinator.pendingRequest)
        XCTAssertEqual(store.calls, [])
    }

    func test_connect_authorizesThenExportsPending() async {
        store.authorized = false
        let coordinator = makeCoordinator()
        coordinator.workoutClosed(request)

        await coordinator.connect()
        await coordinator.waitForExports()

        XCTAssertEqual(store.calls, [.authorize, .delete("2026-03-05"), .save(request)])
        XCTAssertEqual(coordinator.choice, .connected)
        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertNil(coordinator.pendingRequest)
        XCTAssertEqual(defaults.string(forKey: "health.choice"), "connected")
        XCTAssertEqual(makeCoordinator().choice, .connected)
    }

    func test_connect_authorizationFails_keepsUndecided() async {
        store.authorized = false
        store.authorizationError = FakeHealthStore.Failure()
        let coordinator = makeCoordinator()
        coordinator.workoutClosed(request)

        await coordinator.connect()
        await coordinator.waitForExports()

        XCTAssertEqual(coordinator.choice, .undecided)
        XCTAssertNil(coordinator.pendingRequest)
        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertEqual(store.calls, [.authorize])
        XCTAssertNil(defaults.string(forKey: "health.choice"))
    }

    func test_notNow_neverOffersAgain() async {
        let coordinator = makeCoordinator()
        coordinator.workoutClosed(request)

        coordinator.notNow()
        coordinator.workoutClosed(laterRequest)
        await coordinator.waitForExports()

        XCTAssertEqual(coordinator.choice, .declined)
        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertNil(coordinator.pendingRequest)
        XCTAssertEqual(store.calls, [])

        let relaunched = makeCoordinator()
        relaunched.workoutClosed(laterRequest)
        await relaunched.waitForExports()

        XCTAssertEqual(relaunched.choice, .declined)
        XCTAssertFalse(relaunched.isOfferingConnect)
        XCTAssertEqual(store.calls, [])
    }

    func test_connected_exportsEachClose() async {
        defaults.set(HealthChoice.connected.rawValue, forKey: "health.choice")
        let coordinator = makeCoordinator()

        coordinator.workoutClosed(request)
        coordinator.workoutClosed(laterRequest)
        await coordinator.waitForExports()

        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request),
                                     .delete("2026-03-05"), .save(laterRequest)])
    }

    func test_canOfferConnect_onlyWhenNotConnectedAndAvailable() async {
        let coordinator = makeCoordinator()
        XCTAssertTrue(coordinator.canOfferConnect)

        store.isAvailable = false
        XCTAssertFalse(makeCoordinator().canOfferConnect)

        store.isAvailable = true
        await coordinator.connect()
        XCTAssertFalse(coordinator.canOfferConnect)
    }

    // MARK: Watch days

    private func makeCoordinator(skipping days: Set<String>) -> HealthExportCoordinator {
        HealthExportCoordinator(store: store, defaults: defaults, skipDay: { days.contains($0) })
    }

    func test_watchDay_undecided_offersNothing() async {
        let coordinator = makeCoordinator(skipping: ["2026-03-05"])

        coordinator.workoutClosed(request)
        await coordinator.waitForExports()

        XCTAssertFalse(coordinator.isOfferingConnect)
        XCTAssertNil(coordinator.pendingRequest)
        XCTAssertEqual(store.calls, [])
    }

    func test_watchDay_connected_exportsNothing() async {
        defaults.set(HealthChoice.connected.rawValue, forKey: "health.choice")
        let coordinator = makeCoordinator(skipping: ["2026-03-05"])

        coordinator.workoutClosed(request)
        await coordinator.waitForExports()

        XCTAssertEqual(store.calls, [])
    }

    func test_otherDay_stillExports() async {
        defaults.set(HealthChoice.connected.rawValue, forKey: "health.choice")
        let coordinator = makeCoordinator(skipping: ["2026-03-06"])

        coordinator.workoutClosed(request)
        await coordinator.waitForExports()

        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request)])
    }

    func test_removeWorkout_deletesTheDayAfterEarlierExports() async {
        defaults.set(HealthChoice.connected.rawValue, forKey: "health.choice")
        let coordinator = makeCoordinator()

        coordinator.workoutClosed(request)
        coordinator.removeWorkout(dayKey: "2026-03-05")
        await coordinator.waitForExports()

        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request), .delete("2026-03-05")])
    }
}
