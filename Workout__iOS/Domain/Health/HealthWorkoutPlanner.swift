import Foundation

/// One workout to write to Apple Health.
nonisolated struct HealthWorkoutRequest: Equatable, Sendable {
    /// Training day as `yyyy-MM-dd`; at most one Health workout exists per key.
    let dayKey: String
    let start: Date
    let end: Date
}

nonisolated enum HealthWorkoutPlanner {
    /// How long after the training day's 24 hours a session may still open and count for it,
    /// so a workout can run past midnight.
    static let sessionGrace: TimeInterval = 6 * 3_600
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Returns nil when no set was logged since the workout screen opened, or when the session is
    /// not on the training day (a past or future day opened to edit it): saving it would replace
    /// that day's real Health workout with a wrong one.
    /// `finishedAt` is nil for Close; the workout then ends at the last set of the session.
    static func request(dayDate: Date, setLogTimes: [Date], openedAt: Date, finishedAt: Date?,
                        start: Date, calendar: Calendar = .current) -> HealthWorkoutRequest? {
        // Absolute time, not calendar days, so a time-zone change cannot move the window.
        guard openedAt >= dayDate, openedAt < dayDate + 24 * 3_600 + sessionGrace else { return nil }
        guard let lastSet = setLogTimes.filter({ $0 >= openedAt }).max() else { return nil }
        // HealthKit rejects a workout that does not end after it starts.
        let end = max(finishedAt ?? lastSet, start.addingTimeInterval(1))
        return HealthWorkoutRequest(dayKey: dayKey(for: dayDate, calendar: calendar), start: start, end: end)
    }
}
