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

    override func setUpWithError() throws {
        sender = FakeContextSender()
        center = NotificationCenter()
        container = try TestModelContainer.make()
        applied = []
        applyResult = true
        builtForPro = []
    }

    private func makeSession(isPro: Bool = false) -> PhoneWatchSession {
        let generatedAt = generatedAt
        let sleeps = sleeps
        return PhoneWatchSession(
            sender: sender,
            isPro: isPro,
            sleep: { await sleeps.add($0) },
            notificationCenter: center,
            observedContext: container.mainContext,
            makeSnapshot: { [unowned self] isPro in
                builtForPro.append(isPro)
                return WatchSnapshot(isPro: isPro, generatedAt: generatedAt, days: [], gtgPlans: [])
            },
            apply: { [unowned self] event in
                applied.append(event)
                return applyResult
            }
        )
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
        await session.receive(userInfo: try sent.userInfo())?.value
        await settle(session)
        XCTAssertEqual(applied, [sent])
        XCTAssertEqual(sender.contexts.count, 1)
    }

    func test_skippedEvent_sendsNothing() async throws {
        applyResult = false
        let session = makeSession()
        await session.receive(userInfo: try event().userInfo())?.value
        XCTAssertEqual(applied.count, 1)
        XCTAssertNil(session.pendingSend)
        XCTAssertTrue(sender.contexts.isEmpty)
    }

    func test_garbledUserInfo_isIgnored() {
        let session = makeSession()
        XCTAssertNil(session.receive(userInfo: ["event": Data("not json".utf8)]))
        XCTAssertNil(session.receive(userInfo: ["other": 1]))
        XCTAssertTrue(applied.isEmpty)
        XCTAssertNil(session.pendingSend)
    }
}

private actor SleepLog {
    private(set) var durations: [Duration] = []

    func add(_ duration: Duration) {
        durations.append(duration)
    }
}
