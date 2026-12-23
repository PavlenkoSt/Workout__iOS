import Foundation

/// What the phone sends to the watch: the coming days and the active GtG plans.
nonisolated struct WatchSnapshot: Codable, Equatable, Sendable {
    var isPro: Bool
    var generatedAt: Date
    var days: [WatchDay]
    var gtgPlans: [WatchGtgPlan]
    /// The newest watch event ids the phone has applied (or skipped for good), so the watch can stop
    /// re-applying them on top of this snapshot. Missing in older payloads: empty.
    var appliedEventIDs: [UUID] = []
}

nonisolated extension WatchSnapshot {
    private enum CodingKeys: String, CodingKey {
        case isPro, generatedAt, days, gtgPlans, appliedEventIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isPro: try container.decode(Bool.self, forKey: .isPro),
            generatedAt: try container.decode(Date.self, forKey: .generatedAt),
            days: try container.decode([WatchDay].self, forKey: .days),
            gtgPlans: try container.decode([WatchGtgPlan].self, forKey: .gtgPlans),
            appliedEventIDs: try container.decodeIfPresent([UUID].self, forKey: .appliedEventIDs) ?? []
        )
    }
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

/// On the wire a step leaves out `exerciseID` when it equals the card's `id` (every step of a single
/// exercise, the first rung of a ladder), so a long plan stays small. A step with the id still decodes.
nonisolated extension WatchCard {
    private enum CodingKeys: String, CodingKey {
        case id, title, kind, isLadder, restSeconds, steps
    }

    private struct WireStep: Codable {
        var exerciseID: String?
        var stepIndex: Int
        var target: Int
        var isDone: Bool
        var loggedValue: Int?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let steps = try container.decode([WireStep].self, forKey: .steps).map { step in
            WatchStep(exerciseID: step.exerciseID ?? id, stepIndex: step.stepIndex, target: step.target,
                      isDone: step.isDone, loggedValue: step.loggedValue)
        }
        self.init(
            id: id,
            title: try container.decode(String.self, forKey: .title),
            kind: try container.decode(WatchCardKind.self, forKey: .kind),
            isLadder: try container.decode(Bool.self, forKey: .isLadder),
            restSeconds: try container.decode(Int.self, forKey: .restSeconds),
            steps: steps
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(kind, forKey: .kind)
        try container.encode(isLadder, forKey: .isLadder)
        try container.encode(restSeconds, forKey: .restSeconds)
        try container.encode(steps.map { step in
            WireStep(exerciseID: step.exerciseID == id ? nil : step.exerciseID, stepIndex: step.stepIndex,
                     target: step.target, isDone: step.isDone, loggedValue: step.loggedValue)
        }, forKey: .steps)
    }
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

    /// The `WCSession` application context that carries this snapshot: LZFSE-compressed JSON, so a
    /// full week stays well below the application context size limit.
    func context() throws -> [String: Any] {
        let json = try JSONEncoder().encode(self)
        let compressed = try (json as NSData).compressed(using: .lzfse) as Data
        return [Self.contextKey: compressed]
    }

    init(context: [String: Any]) throws {
        guard let data = context[Self.contextKey] as? Data else { throw WatchPayloadError.missingData }
        let json = try (data as NSData).decompressed(using: .lzfse) as Data
        self = try JSONDecoder().decode(Self.self, from: json)
    }
}
