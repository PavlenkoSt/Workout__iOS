import Combine
import Foundation
import os

/// The user's answer to "Save workouts to Apple Health?".
enum HealthChoice: String {
    case undecided, connected, declined
}

/// Decides what happens to a finished workout: ask once, then export or do nothing.
/// The app owns exactly one coordinator, so all exports go through one `HealthExporter`.
@MainActor
final class HealthExportCoordinator: ObservableObject {
    static let choiceKey = "health.choice"
    private static let logger = Logger(subsystem: "com.stanislav-pav.repstation", category: "health")

    @Published private(set) var choice: HealthChoice
    /// True while the one-time connect sheet should show.
    @Published var isOfferingConnect = false
    /// The workout that closed while the sheet was offered; exported if the user connects.
    private(set) var pendingRequest: HealthWorkoutRequest?

    private let store: HealthWorkoutStoring
    private let defaults: UserDefaults
    private let exporter: HealthExporter
    private var lastExport: Task<Void, Never>?

    init(store: HealthWorkoutStoring, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        self.exporter = HealthExporter(store: store)
        choice = defaults.string(forKey: Self.choiceKey).flatMap(HealthChoice.init(rawValue:)) ?? .undecided
    }

    /// For the "Connect Apple Health" menu row.
    var canOfferConnect: Bool { choice != .connected && store.isAvailable }

    /// Called when the workout screen closes. Never waits for Health.
    func workoutClosed(_ request: HealthWorkoutRequest?) {
        guard let request else { return }
        switch choice {
        case .connected:
            export(request)
        case .declined:
            break
        case .undecided:
            guard store.isAvailable else { return }
            pendingRequest = request
            isOfferingConnect = true
        }
    }

    /// Asks for write access, then exports the pending workout. A user who denies in the system
    /// sheet still counts as connected; the exporter checks access and writes nothing.
    func connect() async {
        isOfferingConnect = false
        let pending = pendingRequest
        pendingRequest = nil
        do {
            try await store.requestAuthorization()
        } catch {
            Self.logger.error("Health authorization failed: \(error, privacy: .public)")
            return
        }
        setChoice(.connected)
        if let pending { export(pending) }
    }

    /// "Not now" or a swipe-down: never asks again automatically.
    func notNow() {
        isOfferingConnect = false
        pendingRequest = nil
        setChoice(.declined)
    }

    /// Waits for the exports started so far (for tests).
    func waitForExports() async {
        await lastExport?.value
    }

    private func setChoice(_ newChoice: HealthChoice) {
        choice = newChoice
        defaults.set(newChoice.rawValue, forKey: Self.choiceKey)
    }

    /// Chains each export after the previous one, so they reach the exporter in close order.
    private func export(_ request: HealthWorkoutRequest) {
        let previous = lastExport
        let exporter = exporter
        lastExport = Task {
            await previous?.value
            await exporter.export(request)
        }
    }
}
