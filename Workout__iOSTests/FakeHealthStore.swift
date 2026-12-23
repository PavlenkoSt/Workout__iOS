import Foundation
@testable import Workout__iOS

/// In-memory `HealthWorkoutStoring` that records the authorization and write calls in order.
nonisolated final class FakeHealthStore: HealthWorkoutStoring, @unchecked Sendable {
    enum Call: Equatable {
        case authorize
        case delete(String)
        case save(HealthWorkoutRequest)
    }

    struct Failure: Error {}

    private let lock = NSLock()
    private var _calls: [Call] = []
    private var _isAvailable = true
    private var _authorized = true
    private var _authorizationError: Error?
    private var _deleteError: Error?
    private var _saveError: Error?
    private var _deleteDelay: Duration?

    var calls: [Call] { lock.withLock { _calls } }

    var isAvailable: Bool {
        get { lock.withLock { _isAvailable } }
        set { lock.withLock { _isAvailable = newValue } }
    }

    var authorized: Bool {
        get { lock.withLock { _authorized } }
        set { lock.withLock { _authorized = newValue } }
    }

    /// Thrown by `requestAuthorization()`; access then stays as it was.
    var authorizationError: Error? {
        get { lock.withLock { _authorizationError } }
        set { lock.withLock { _authorizationError = newValue } }
    }

    var deleteError: Error? {
        get { lock.withLock { _deleteError } }
        set { lock.withLock { _deleteError = newValue } }
    }

    var saveError: Error? {
        get { lock.withLock { _saveError } }
        set { lock.withLock { _saveError = newValue } }
    }

    /// Suspends each delete, so that concurrent callers can overlap.
    var deleteDelay: Duration? {
        get { lock.withLock { _deleteDelay } }
        set { lock.withLock { _deleteDelay = newValue } }
    }

    func isAuthorized() -> Bool { authorized }

    func requestAuthorization() async throws {
        record(.authorize)
        if let authorizationError { throw authorizationError }
        authorized = true
    }

    func deleteWorkouts(dayKey: String) async throws {
        record(.delete(dayKey))
        if let deleteDelay { try await Task.sleep(for: deleteDelay) }
        if let deleteError { throw deleteError }
    }

    func saveWorkout(_ request: HealthWorkoutRequest) async throws {
        record(.save(request))
        if let saveError { throw saveError }
    }

    private func record(_ call: Call) {
        lock.withLock { _calls.append(call) }
    }
}
