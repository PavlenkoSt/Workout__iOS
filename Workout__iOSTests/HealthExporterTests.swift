import XCTest
@testable import Workout__iOS

@MainActor
final class HealthExporterTests: XCTestCase {
    private let request = HealthWorkoutRequest(dayKey: "2026-03-05",
                                               start: Date(timeIntervalSince1970: 1_000_000),
                                               end: Date(timeIntervalSince1970: 1_000_600))
    private let store = FakeHealthStore()
    private lazy var exporter = HealthExporter(store: store)

    func test_export_deletesDayThenSaves() async {
        await exporter.export(request)

        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request)])
    }

    func test_export_skipsWhenUnavailable() async {
        store.isAvailable = false

        await exporter.export(request)

        XCTAssertEqual(store.calls, [])
    }

    func test_export_skipsWhenNotAuthorized() async {
        store.authorized = false

        await exporter.export(request)

        XCTAssertEqual(store.calls, [])
    }

    func test_export_doesNotSaveWhenDeleteFails() async {
        store.deleteError = FakeHealthStore.Failure()

        await exporter.export(request)

        XCTAssertEqual(store.calls, [.delete("2026-03-05")])
    }

    func test_export_saveErrorIsSwallowed() async {
        store.saveError = FakeHealthStore.Failure()

        await exporter.export(request)

        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request)])
    }

    func test_export_concurrentCallsDoNotInterleave() async {
        store.deleteDelay = .milliseconds(50)
        let exporter = exporter
        let request = request

        async let first: Void = exporter.export(request)
        async let second: Void = exporter.export(request)
        _ = await (first, second)

        XCTAssertEqual(store.calls, [.delete("2026-03-05"), .save(request),
                                     .delete("2026-03-05"), .save(request)])
    }

    func test_removeWorkout_deletesDay() async {
        await exporter.removeWorkout(dayKey: "2026-03-05")

        XCTAssertEqual(store.calls, [.delete("2026-03-05")])
    }
}
