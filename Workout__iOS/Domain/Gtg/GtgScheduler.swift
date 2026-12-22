import Foundation

/// When to remind about the rest of today's GtG sets.
enum GtgScheduler {
    /// Times on the day of `now`, never before it, every `intervalMinutes` up to and including
    /// `windowEnd`, at most one for each set still missing from the goal.
    /// The times sit on a fixed grid: the last set of today plus whole intervals, or window start plus
    /// whole intervals when there is no set today. So a later `now` in the same interval gives the same times.
    /// `windowStart` and `windowEnd` are minutes from midnight.
    static func reminderTimes(windowStart: Int, windowEnd: Int, intervalMinutes: Int, setsToday: Int, setsGoal: Int,
                              lastSetAt: Date?, now: Date, calendar: Calendar) -> [Date] {
        let remaining = setsGoal - setsToday
        let end = time(windowEnd, on: now, calendar: calendar)
        guard remaining > 0, now <= end else { return [] }

        let interval = TimeInterval(max(1, intervalMinutes) * 60)
        let start = time(windowStart, on: now, calendar: calendar)
        let earliest = max(start, roundedUpToMinute(now))
        let anchor: Date
        let minSteps: Double
        if let lastSetAt, calendar.isDate(lastSetAt, inSameDayAs: now) {
            anchor = lastSetAt
            minSteps = 1
        } else {
            anchor = start
            minSteps = 0
        }
        let steps = max(minSteps, (earliest.timeIntervalSince(anchor) / interval).rounded(.up))
        var next = anchor.addingTimeInterval(steps * interval)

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
