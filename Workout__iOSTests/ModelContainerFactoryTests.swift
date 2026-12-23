import CoreData
import SwiftData
import XCTest
@testable import Workout__iOS

@MainActor
final class ModelContainerFactoryTests: XCTestCase {
    private struct LoadError: Error {}

    // MARK: - ModelContainerFactory

    func test_usesCloudKitWhenItLoads() throws {
        let cloud = try TestModelContainer.make()
        var localCalls = 0

        let (container, mode) = try ModelContainerFactory.make(
            cloudKit: { cloud },
            local: { localCalls += 1; return try TestModelContainer.make() }
        )

        XCTAssertEqual(mode, .cloudKit)
        XCTAssertTrue(container === cloud)
        XCTAssertEqual(localCalls, 0)
    }

    func test_fallsBackToLocalWhenCloudKitThrows() throws {
        let local = try TestModelContainer.make()

        let (container, mode) = try ModelContainerFactory.make(
            cloudKit: { throw LoadError() },
            local: { local }
        )

        XCTAssertEqual(mode, .localOnly)
        XCTAssertTrue(container === local)
    }

    func test_throwsWhenBothFail() {
        XCTAssertThrowsError(try ModelContainerFactory.make(
            cloudKit: { throw LoadError() },
            local: { throw LoadError() }
        ))
    }

    /// Both containers must open the store the app used before sync, or old data disappears.
    func test_bothConfigurations_keepTheDefaultStoreURL() {
        let today = ModelConfiguration(isStoredInMemoryOnly: false).url

        XCTAssertEqual(ModelContainerFactory.cloudKitConfiguration().url, today)
        XCTAssertEqual(ModelContainerFactory.localConfiguration().url, today)
        XCTAssertEqual(ModelContainerFactory.cloudKitConfiguration().cloudKitContainerIdentifier,
                       "iCloud.com.stanislav-pav.repstation")
        XCTAssertNil(ModelContainerFactory.localConfiguration().cloudKitContainerIdentifier)
    }

    // MARK: - SyncMergeScheduler

    private func makeScheduler(center: NotificationCenter,
                               onMerge: @escaping () -> Void) throws -> SyncMergeScheduler {
        let container = try TestModelContainer.make()
        return SyncMergeScheduler(context: container.mainContext, debounce: .milliseconds(50),
                                  notificationCenter: center,
                                  merge: { _ in onMerge(); return MergeReport() })
    }

    private func wait(_ seconds: Double = 0.3) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }

    func test_start_mergesNow() throws {
        var runs = 0
        let scheduler = try makeScheduler(center: NotificationCenter()) { runs += 1 }

        scheduler.start()

        XCTAssertEqual(runs, 1)
    }

    func test_remoteChanges_mergeOnceAfterDebounce() async throws {
        let center = NotificationCenter()
        var runs = 0
        let scheduler = try makeScheduler(center: center) { runs += 1 }
        scheduler.start()

        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        center.post(name: .NSPersistentStoreRemoteChange, object: nil)
        XCTAssertEqual(runs, 1, "debounced: no run before the delay")

        try await wait()
        XCTAssertEqual(runs, 2)
    }

    func test_sceneBecameActive_mergesAfterDebounce() async throws {
        var runs = 0
        let scheduler = try makeScheduler(center: NotificationCenter()) { runs += 1 }

        scheduler.sceneBecameActive()
        scheduler.sceneBecameActive()
        XCTAssertEqual(runs, 0)

        try await wait()
        XCTAssertEqual(runs, 1)
    }

    func test_mergeError_isSwallowed() async throws {
        let container = try TestModelContainer.make()
        var runs = 0
        let scheduler = SyncMergeScheduler(context: container.mainContext, debounce: .milliseconds(50),
                                           notificationCenter: NotificationCenter(),
                                           merge: { _ in runs += 1; throw LoadError() })
        scheduler.start()
        scheduler.sceneBecameActive()
        try await wait()
        XCTAssertEqual(runs, 2)
    }
}
