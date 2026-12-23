import Foundation

/// The screen state of a running watch workout, saved as JSON after each change so the workout
/// comes back after the watch app is killed (Health workout recovery or a relaunch).
/// It also keeps the day as it was at the start, for when a new snapshot no longer has that day.
nonisolated struct WatchWorkoutState: Codable, Equatable, Sendable {
    nonisolated struct Rest: Codable, Equatable, Sendable {
        var cardID: String
        var startedAt: Date
        var endsAt: Date
    }

    /// A workout older than this is not restored: the phone's "recorded on watch" mark lasts as long.
    static let maxRestoreAge: TimeInterval = 6 * 3600

    /// The day at the start of the workout.
    var day: WatchDay
    var startedAt: Date
    var currentCardID: String?
    var rest: Rest?
    /// Steps logged in this workout, as `stepKey`, without duplicates.
    private(set) var loggedSteps: [String] = []
    /// `workoutStarted` went to the phone. Saved, so a recovered workout neither sends it again nor forgets it.
    private(set) var startedEventSent = false

    init(day: WatchDay, startedAt: Date, currentCardID: String? = nil) {
        self.day = day
        self.startedAt = startedAt
        self.currentCardID = currentCardID
    }

    var dayKey: String { day.dayKey }

    static func stepKey(exerciseID: String, stepIndex: Int) -> String { "\(exerciseID)#\(stepIndex)" }

    /// Adds a logged step once. A stale snapshot can offer the same step again; it counts once.
    mutating func recordLogged(_ key: String) {
        guard !loggedSteps.contains(key) else { return }
        loggedSteps.append(key)
    }

    /// Takes back an undone step. A step not logged in this workout changes nothing.
    mutating func removeLogged(_ key: String) {
        loggedSteps.removeAll { $0 == key }
    }

    /// True once, when `workoutStarted` must go to the phone: a Health session runs and a set is logged.
    /// A workout with no sets never sends it, so the phone keeps its own Health save for that day.
    mutating func markStartedEventIfNeeded(hasHealthSession: Bool) -> Bool {
        guard hasHealthSession, !startedEventSent, !loggedSteps.isEmpty else { return false }
        startedEventSent = true
        return true
    }

    /// The rest that is still running at `now`, nil when it ended.
    func activeRest(at now: Date) -> Rest? {
        guard let rest, rest.endsAt > now else { return nil }
        return rest
    }

    /// True when a saved workout may come back at `now`: started within `maxRestoreAge`, not in the future.
    func isRestorable(at now: Date) -> Bool {
        let age = now.timeIntervalSince(startedAt)
        return age >= 0 && age < Self.maxRestoreAge
    }

    func encoded() throws -> Data { try JSONEncoder().encode(self) }

    init(data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}
