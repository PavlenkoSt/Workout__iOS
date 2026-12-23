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
    private let debounce: Duration = .milliseconds(150)
    /// Long enough for one debounce and the main-actor hop.
    private let settle: Duration = .milliseconds(500)
    private let generatedAt = Date(timeIntervalSince1970: 1_800_000_000)

    private var sender: FakeContextSender!
    private var center: NotificationCenter!
    private var container: ModelContainer!
    private var applied: [WatchEvent] = []
    private var applyResult = true
    private var builtForPro: [Bool] = []

    override func setUpWithError() throws {
        sender = FakeContextSender()
        center = NotificationCenter()
        container = try TestModelContainer.make()
        applied = []
        applyResult = true
        builtForPro = []
    }

    private func makeSession() -> PhoneWatchSession {
        let generatedAt = generatedAt
        return PhoneWatchSession(
            sender: sender,
            debounce: debounce,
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

    func test_threeTriggersWithinTheDebounce_sendOneContext() async throws {
        let session = makeSession()
        session.snapshotNeeded()
        session.snapshotNeeded()
        session.snapshotNeeded()
        try await Task.sleep(for: settle)
        XCTAssertEqual(sender.contexts.count, 1)
        XCTAssertEqual(sender.snapshots.first?.generatedAt, generatedAt)
    }

    func test_triggersAfterTheDebounce_sendAgain() async throws {
        let session = makeSession()
        session.snapshotNeeded()
        try await Task.sleep(for: settle)
        session.snapshotNeeded()
        try await Task.sleep(for: settle)
        XCTAssertEqual(sender.contexts.count, 2)
    }

    func test_unsupportedSender_sendsNothing() async throws {
        sender.isSupported = false
        let session = makeSession()
        session.start()
        session.snapshotNeeded()
        session.isPro = true
        try await Task.sleep(for: settle)
        XCTAssertTrue(sender.contexts.isEmpty)
        XCTAssertTrue(builtForPro.isEmpty)
    }

    func test_start_launchSaveAndRemoteChange_sendOneContext() async throws {
        let session = makeSession()
        session.start()
        center.post(name: ModelContext.didSave, object: container.mainContext)
        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        try await Task.sleep(for: settle)
        XCTAssertEqual(sender.contexts.count, 1)
        _ = session
    }

    func test_saveAfterStart_sendsAgain() async throws {
        let session = makeSession()
        session.start()
        try await Task.sleep(for: settle)
        center.post(name: ModelContext.didSave, object: container.mainContext)
        try await Task.sleep(for: settle)
        XCTAssertEqual(sender.contexts.count, 2)
        _ = session
    }

    func test_proChange_sendsTheNewValue() async throws {
        let session = makeSession()
        session.isPro = true
        try await Task.sleep(for: settle)
        XCTAssertEqual(sender.snapshots.map(\.isPro), [true])
    }

    func test_receivedEvent_isApplied_thenASnapshotGoes() async throws {
        let session = makeSession()
        let sent = event()
        session.receive(userInfo: try sent.userInfo())
        try await Task.sleep(for: settle)
        XCTAssertEqual(applied, [sent])
        XCTAssertEqual(sender.contexts.count, 1)
    }

    func test_skippedEvent_sendsNothing() async throws {
        applyResult = false
        let session = makeSession()
        session.receive(userInfo: try event().userInfo())
        try await Task.sleep(for: settle)
        XCTAssertEqual(applied.count, 1)
        XCTAssertTrue(sender.contexts.isEmpty)
    }

    func test_garbledUserInfo_isIgnored() async throws {
        let session = makeSession()
        session.receive(userInfo: ["event": Data("not json".utf8)])
        session.receive(userInfo: ["other": 1])
        try await Task.sleep(for: settle)
        XCTAssertTrue(applied.isEmpty)
        XCTAssertTrue(sender.contexts.isEmpty)
    }
}
