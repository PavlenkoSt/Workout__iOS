import Foundation

/// When to remind about the rest of today's GtG sets.
enum GtgScheduler {
    /// Times on the day of `now`, never before it, every `intervalMinutes` up to and including
    /// `windowEnd`, at most one for each set still missing from the goal.
    /// `windowStart` and `windowEnd` are minutes from midnight.
    static func reminderTimes(windowStart: Int, windowEnd: Int, intervalMinutes: Int, setsToday: Int, setsGoal: Int,
                              lastSetAt: Date?, now: Date, calendar: Calendar) -> [Date] {
        let remaining = setsGoal - setsToday
        let end = time(windowEnd, on: now, calendar: calendar)
        guard remaining > 0, now <= end else { return [] }

        let interval = TimeInterval(max(1, intervalMinutes) * 60)
        var next = max(time(windowStart, on: now, calendar: calendar), roundedUpToMinute(now))
        if let lastSetAt, calendar.isDate(lastSetAt, inSameDayAs: now) {
            next = max(next, lastSetAt.addingTimeInterval(interval))
        }

        var times: [Date] = []
        while next <= end && times.count < remaining {
            times.append(next)
            next = next.addingTimeInterval(interval)
        }
        return times
    }

    /// The wall-clock time `minutes` after midnight, on the day of `day`.
    private static func time(_ minutes: Int, on day: Date, calendar: Calendar) -> Date {
        let minutes = min(max(0, minutes), 24 * 60 - 1)
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)!
    }

    private static func roundedUpToMinute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
    }
}
