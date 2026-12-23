import Foundation

/// Something the user did on the watch, sent to the phone.
nonisolated struct WatchEvent: Codable, Equatable, Sendable {
    nonisolated enum Kind: Codable, Equatable, Sendable {
        case logSet(exerciseID: String, stepIndex: Int, value: Int)
        case logHold(exerciseID: String, stepIndex: Int, seconds: Int)
        case undo(exerciseID: String, stepIndex: Int)
        case gtgLog(planID: String, value: Int)
        case workoutStarted(dayKey: String)
        case workoutRecorded(dayKey: String, start: Date, end: Date)
    }

    /// Lets the phone apply each event once.
    var eventID: UUID
    var at: Date
    var kind: Kind
}

/// A `WCSession` dictionary without the expected `Data` entry.
nonisolated enum WatchPayloadError: Error {
    case missingData
}

nonisolated extension WatchEvent {
    private static let userInfoKey = "event"

    /// The `transferUserInfo` dictionary that carries this event.
    func userInfo() throws -> [String: Any] {
        [Self.userInfoKey: try JSONEncoder().encode(self)]
    }

    init(userInfo: [String: Any]) throws {
        guard let data = userInfo[Self.userInfoKey] as? Data else { throw WatchPayloadError.missingData }
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}
