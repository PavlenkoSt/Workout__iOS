import CoreData
import SwiftData
import XCTest
@testable import Workout__iOS

@MainActor
private final class FakeContextSender: WatchContextSending {
    var isSupported = true
    private(set) var contexts: [[String: Any]] = []

    func send(context: [String: Any]) throws {
        contexts.append(context)
    }

    var snapshots: [WatchSnapshot] {
        contexts.compactMap { try? WatchSnapshot(context: $0) }
    }
}

@MainActor
final class PhoneWatchSessionTests: XCTestCase {
    private let generatedAt = Date(timeIntervalSince1970: 1_800_000_000)

    private var sender: FakeContextSender!
    private var center: NotificationCenter!
    private var container: ModelContainer!
    private var applied: [WatchEvent] = []
    private var applyResult = true
    private var builtForPro: [Bool] = []
    /// Durations the debounce asked to wait; the fake sleep returns at once.
    private let sleeps = SleepLog()
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        suiteName = "PhoneWatchSessionTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        sender = FakeContextSender()
        center = NotificationCenter()
        container = try TestModelContainer.make()
        applied = []
        applyResult = true
        builtForPro = []
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    /// `isPro` nil: Pro not known yet. `attached` false: no applier yet.
    private func makeSession(isPro: Bool? = false, attached: Bool = true) -> PhoneWatchSession {
        let generatedAt = generatedAt
        let sleeps = sleeps
        let session = PhoneWatchSession(
            sender: sender,
            isPro: isPro,
            sleep: { await sleeps.add($0) },
            notificationCenter: center,
            observedContext: container.mainContext,
            defaults: defaults,
            makeSnapshot: { [unowned self] isPro in
                builtForPro.append(isPro)
                return WatchSnapshot(isPro: isPro, generatedAt: generatedAt, days: [], gtgPlans: [])
            }
        )
        if attached { attach(session) }
        return session
    }

    private func attach(_ session: PhoneWatchSession) {
        session.attach { [unowned self] event in
            applied.append(event)
            return applyResult
        }
    }

    private func event() -> WatchEvent {
        WatchEvent(eventID: UUID(), at: generatedAt, kind: .gtgLog(planID: "p1", value: 5))
    }

    /// Waits for the debounced send in flight, if any.
    private func settle(_ session: PhoneWatchSession) async {
        await session.pendingSend?.value
    }

    func test_threeTriggersWithinTheDebounce_sendOneContext() async {
        let session = makeSession()
        session.snapshotNeeded()
        session.snapshotNeeded()
        session.snapshotNeeded()
        await settle(session)
        XCTAssertEqual(sender.contexts.count, 1)
        XCTAssertEqual(sender.snapshots.first?.generatedAt, generatedAt)
        let waits = await sleeps.durations
        XCTAssertEqual(Set(waits), [.seconds(1)])
    }

    func test_triggersAfterTheDebounce_sendAgain() async {
        let session = makeSession()
        session.snapshotNeeded()
        await settle(session)
        session.snapshotNeeded()
        await settle(session)
        XCTAssertEqual(sender.contexts.count, 2)
    }

    func test_unsupportedSender_sendsNothing() async {
        sender.isSupported = false
        let session = makeSession()
        session.start()
        session.snapshotNeeded()
        session.isPro = true
        XCTAssertNil(session.pendingSend)
        XCTAssertTrue(sender.contexts.isEmpty)
        XCTAssertTrue(builtForPro.isEmpty)
    }

    func test_start_launchSaveAndRemoteChange_sendOneContext() async {
        let session = makeSession()
        session.start()
        center.post(name: ModelContext.didSave, object: container.mainContext)
        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        await settle(session)
        XCTAssertEqual(sender.contexts.count, 1)
    }

    func test_saveAfterStart_sendsAgain() async {
        let session = makeSession()
        session.start()
        await settle(session)
        center.post(name: ModelContext.didSave, object: container.mainContext)
        await settle(session)
        XCTAssertEqual(sender.contexts.count, 2)
    }

    func test_isProFromInit_goesInTheFirstSnapshot() async {
        let session = makeSession(isPro: true)
        session.start()
        await settle(session)
        XCTAssertEqual(sender.snapshots.map(\.isPro), [true])
    }

    func test_proChange_sendsTheNewValue() async {
        let session = makeSession()
        session.isPro = true
        await settle(session)
        XCTAssertEqual(sender.snapshots.map(\.isPro), [true])
    }

    func test_receivedEvent_isApplied_thenASnapshotGoes() async throws {
        let session = makeSession()
        let sent = event()
        session.receive(userInfo: try sent.userInfo())
        await session.flushEvents()
        await settle(session)
        XCTAssertEqual(applied, [sent])
        XCTAssertEqual(sender.contexts.count, 1)
    }

    func test_skippedEvent_sendsNothing() async throws {
        applyResult = false
        let session = makeSession()
        session.receive(userInfo: try event().userInfo())
        await session.flushEvents()
        XCTAssertEqual(applied.count, 1)
        XCTAssertNil(session.pendingSend)
        XCTAssertTrue(sender.contexts.isEmpty)
    }

    func test_garbledUserInfo_isIgnored() async {
        let session = makeSession()
        XCTAssertFalse(session.receive(userInfo: ["event": Data("not json".utf8)]))
        XCTAssertFalse(session.receive(userInfo: ["other": 1]))
        await session.flushEvents()
        XCTAssertTrue(applied.isEmpty)
        XCTAssertNil(session.pendingSend)
    }

    // MARK: Order

    func test_manyEvents_areAppliedInArrivalOrder() async throws {
        let session = makeSession()
        let sent = (0..<50).map { _ in event() }
        for event in sent {
            session.receive(userInfo: try event.userInfo())
        }
        await session.flushEvents()
        XCTAssertEqual(applied, sent)
    }

    // MARK: Before the applier is attached

    func test_eventsBeforeAttach_waitThenApplyInOrder() async throws {
        let session = makeSession(attached: false)
        let sent = [event(), event(), event()]
        for event in sent {
            session.receive(userInfo: try event.userInfo())
        }
        await session.flushEvents()
        XCTAssertTrue(applied.isEmpty)
        XCTAssertNil(session.pendingSend, "Nothing changed yet, so no snapshot goes")

        attach(session)
        XCTAssertEqual(applied, sent)
        await settle(session)
        XCTAssertEqual(sender.contexts.count, 1, "Applied buffered events send one snapshot")

        let later = event()
        session.receive(userInfo: try later.userInfo())
        await session.flushEvents()
        XCTAssertEqual(applied, sent + [later])
    }

    func test_bufferedEvents_areSaved_andApplyInTheNextSession() async throws {
        let first = makeSession(attached: false)
        let sent = event()
        first.receive(userInfo: try sent.userInfo())
        await first.flushEvents()

        let next = makeSession(attached: false)
        attach(next)
        XCTAssertEqual(applied, [sent])
        XCTAssertNil(defaults.data(forKey: PhoneWatchSession.bufferedEventsKey), "Applied events leave the buffer")
    }

    // MARK: First send waits for the entitlement check

    func test_unknownPro_holdsTheFirstSendUntilEntitlementsChecked() async {
        let session = makeSession(isPro: nil)
        session.start()
        center.post(name: ModelContext.didSave, object: container.mainContext)
        session.isPro = false
        await settle(session)
        XCTAssertNil(session.pendingSend)
        XCTAssertTrue(sender.contexts.isEmpty)
        XCTAssertTrue(builtForPro.isEmpty)

        session.entitlementsChecked(isPro: true)
        await settle(session)
        XCTAssertEqual(sender.snapshots.map(\.isPro), [true], "One send, with the checked value")

        session.entitlementsChecked(isPro: true)
        XCTAssertEqual(sender.contexts.count, 1, "A later check with the same value sends nothing")
        session.entitlementsChecked(isPro: false)
        await settle(session)
        XCTAssertEqual(sender.snapshots.map(\.isPro), [true, false])
    }

    func test_unknownPro_withNoRequest_sendsAtTheCheck() async {
        let session = makeSession(isPro: nil)
        session.entitlementsChecked(isPro: false)
        await settle(session)
        XCTAssertTrue(sender.contexts.isEmpty, "No trigger was held, so nothing goes")
    }

    // MARK: Snapshot contents

    func test_snapshot_carriesTheNewestAppliedEventIDs() throws {
        let ids = (0..<150).map { _ in UUID() }
        defaults.set(ids.map(\.uuidString), forKey: WatchEventApplier.appliedIDsKey)
        let snapshot = try XCTUnwrap(PhoneWatchSession.snapshot(in: container.mainContext, isPro: true,
                                                                now: generatedAt, defaults: defaults))
        XCTAssertEqual(snapshot.appliedEventIDs, Array(ids.suffix(PhoneWatchSession.acknowledgedIDsLimit)))
        XCTAssertEqual(PhoneWatchSession.acknowledgedIDsLimit, 100)
    }
}

private actor SleepLog {
    private(set) var durations: [Duration] = []

    func add(_ duration: Duration) {
        durations.append(duration)
    }
}
