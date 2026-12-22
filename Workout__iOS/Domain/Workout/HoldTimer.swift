import Foundation

/// State of one timed hold: a short get-ready countdown, then a hold that counts up.
/// Everything derives from `startedAt`, so backgrounding or view updates lose no time.
struct HoldTimer: Equatable {
    enum Phase: Equatable { case idle, getReady, holding }

    static let getReadySeconds = 3

    /// When the get-ready countdown began.
    private(set) var startedAt: Date?

    func phase(at date: Date) -> Phase {
        guard let startedAt else { return .idle }
        return date.timeIntervalSince(startedAt) < TimeInterval(Self.getReadySeconds) ? .getReady : .holding
    }

    /// 3, 2, 1 during get-ready, then 0.
    func getReadyRemaining(at date: Date) -> Int {
        guard let startedAt else { return 0 }
        let remaining = TimeInterval(Self.getReadySeconds) - date.timeIntervalSince(startedAt)
        return min(Self.getReadySeconds, max(0, Int(ceil(remaining))))
    }

    /// Whole seconds since the hold began, 0 before it.
    func holdElapsed(at date: Date) -> Int {
        guard let startedAt else { return 0 }
        let elapsed = date.timeIntervalSince(startedAt) - TimeInterval(Self.getReadySeconds)
        return max(0, Int(floor(elapsed)))
    }

    mutating func start(at date: Date) {
        startedAt = date
    }

    mutating func reset() {
        startedAt = nil
    }
}
