import Foundation

/// A haptic/sound moment during a hold.
enum HoldCue: Equatable { case tick, targetSoon, targetReached }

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

    /// True from start until reset: get-ready or holding.
    var isActive: Bool { startedAt != nil }

    /// Held seconds from which cancelling asks "Discard this hold?" first.
    static let confirmDiscardSeconds = 3

    func needsDiscardConfirmation(at date: Date) -> Bool {
        isActive && holdElapsed(at: date) >= Self.confirmDiscardSeconds
    }

    /// The whole second on screen: -3, -2, -1 during get-ready, then the held seconds; nil when idle.
    /// A change of this value is one cue moment.
    func cueSecond(at date: Date) -> Int? {
        switch phase(at: date) {
        case .idle: return nil
        case .getReady: return -getReadyRemaining(at: date)
        case .holding: return holdElapsed(at: date)
        }
    }

    /// The cue for a `cueSecond`: a tick each get-ready second and at the start of the hold,
    /// a warning at each of the last 3 seconds before the target, and the target itself.
    static func cue(forSecond second: Int, target: Int) -> HoldCue? {
        if second <= 0 { return .tick }
        if second == target { return .targetReached }
        if second >= target - 3 && second < target { return .targetSoon }
        return nil
    }

    mutating func start(at date: Date) {
        startedAt = date
    }

    mutating func reset() {
        startedAt = nil
    }
}
