import Foundation

/// The watch's own step and GtG events of the last hours that the phone has not acknowledged yet.
/// They go again on top of every phone snapshot, so an old snapshot (made before the phone got the
/// events) never takes back what the user logged on the wrist. Pure, so the phone test target can check it.
nonisolated struct WatchPendingEvents: Codable, Equatable, Sendable {
    /// An event older than this is dropped, acknowledged or not.
    static let maxAge: TimeInterval = 6 * 3600

    private(set) var events: [WatchEvent] = []

    init(events: [WatchEvent] = []) {
        self.events = events
    }

    /// Keeps `event` when it can change a snapshot (a step or a GtG log).
    mutating func add(_ event: WatchEvent) {
        switch event.kind {
        case .logSet, .logHold, .undo, .gtgLog:
            guard !events.contains(where: { $0.eventID == event.eventID }) else { return }
            events.append(event)
        case .workoutStarted, .workoutRecorded:
            break
        }
    }

    /// Drops the events the phone acknowledged and the ones older than `maxAge` at `now`.
    mutating func prune(acknowledged: [UUID], now: Date) {
        let acknowledged = Set(acknowledged)
        events.removeAll { event in
            acknowledged.contains(event.eventID) || now.timeIntervalSince(event.at) >= Self.maxAge
        }
    }

    /// `phoneSnapshot` with these events applied in order. A step event is idempotent (`applying`
    /// logs only the next undone step), so a step the phone already shows done stays as it is.
    /// A GtG log counts only when it was made on the snapshot's day: an earlier day's set is not today's.
    func reapplied(on phoneSnapshot: WatchSnapshot, calendar: Calendar = .current) -> WatchSnapshot {
        let snapshotDay = DayKey.string(for: phoneSnapshot.generatedAt, calendar: calendar)
        return events.reduce(phoneSnapshot) { snapshot, event in
            if case .gtgLog = event.kind, DayKey.string(for: event.at, calendar: calendar) != snapshotDay {
                return snapshot
            }
            return snapshot.applying(event)
        }
    }

    /// What the watch shows for a new phone snapshot: acknowledged and old events dropped from `self`,
    /// the rest applied on top.
    mutating func merge(_ phoneSnapshot: WatchSnapshot, now: Date, calendar: Calendar = .current) -> WatchSnapshot {
        prune(acknowledged: phoneSnapshot.appliedEventIDs, now: now)
        return reapplied(on: phoneSnapshot, calendar: calendar)
    }

    func encoded() throws -> Data { try JSONEncoder().encode(self) }

    init(data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}
