import Foundation

/// What the phone sends to the watch: the coming days and the active GtG plans.
nonisolated struct WatchSnapshot: Codable, Equatable, Sendable {
    var isPro: Bool
    var generatedAt: Date
    var days: [WatchDay]
    var gtgPlans: [WatchGtgPlan]
}

nonisolated struct WatchDay: Codable, Equatable, Sendable {
    /// `DayKey` of `date`.
    var dayKey: String
    var date: Date
    var cards: [WatchCard]
}

nonisolated enum WatchCardKind: String, Codable, Equatable, Sendable {
    case reps, seconds, session
}

nonisolated struct WatchCard: Codable, Equatable, Sendable {
    var id: String
    var title: String
    var kind: WatchCardKind
    var isLadder: Bool
    var restSeconds: Int
    var steps: [WatchStep]
}

nonisolated struct WatchStep: Codable, Equatable, Sendable {
    var exerciseID: String
    /// 0-based set index within the exercise.
    var stepIndex: Int
    var target: Int
    var isDone: Bool
    var loggedValue: Int?
}

nonisolated struct WatchGtgPlan: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var unitLabel: String
    var perSet: Int
    /// Sum of today's set values.
    var todayTotal: Int
    /// `perSet * setsGoal`.
    var goal: Int
    /// Number of sets logged today, for "7 / 8".
    var setsToday: Int
    var setsGoal: Int
}

nonisolated extension WatchSnapshot {
    private static let contextKey = "snapshot"

    /// The `WCSession` application context that carries this snapshot.
    func context() throws -> [String: Any] {
        [Self.contextKey: try JSONEncoder().encode(self)]
    }

    init(context: [String: Any]) throws {
        guard let data = context[Self.contextKey] as? Data else { throw WatchPayloadError.missingData }
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}
