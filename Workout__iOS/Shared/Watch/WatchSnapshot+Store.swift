import Foundation

/// Rules the watch store follows when it shows, replaces and dates a snapshot. Pure, so the phone
/// test target can check them.
nonisolated extension WatchSnapshot {
    /// The snapshot as of `now`: when it was made on an earlier day, today's GtG counts are 0
    /// and `generatedAt` moves to `now`, so a set logged now counts for today.
    func rolledOver(to now: Date, calendar: Calendar = .current) -> WatchSnapshot {
        guard DayKey.string(for: generatedAt, calendar: calendar) != DayKey.string(for: now, calendar: calendar) else {
            return self
        }
        var result = self
        result.generatedAt = now
        for index in result.gtgPlans.indices {
            result.gtgPlans[index].todayTotal = 0
            result.gtgPlans[index].setsToday = 0
        }
        return result
    }

    /// True when a phone snapshot must replace what the watch shows. The same phone snapshot again
    /// (for example at activation) changes nothing, so the watch's own events stay applied
    /// until the phone sends a newer one.
    static func shouldReplace(shownPhoneGeneratedAt: Date?, with phoneSnapshot: WatchSnapshot) -> Bool {
        phoneSnapshot.generatedAt != shownPhoneGeneratedAt
    }

    /// True when `now` is past the days a phone snapshot made at `phoneGeneratedAt` covers
    /// (that day through `dayCount - 1` days later), so a missing day means "old plan", not "rest day".
    static func isOutdated(phoneGeneratedAt: Date, at now: Date, dayCount: Int = 7,
                           calendar: Calendar = .current) -> Bool {
        let first = calendar.startOfDay(for: phoneGeneratedAt)
        guard let end = calendar.date(byAdding: .day, value: dayCount, to: first) else { return false }
        return now >= end
    }
}
