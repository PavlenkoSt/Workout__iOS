//
//  ProgramScheduler.swift
//  Workout__iOS
//

import Foundation

/// Puts the sessions of a program on calendar dates.
enum ProgramScheduler {
    /// 1 = Monday … 7 = Sunday, whatever `calendar.firstWeekday` is.
    static func weekday(of date: Date, calendar: Calendar) -> Int {
        // `Calendar` counts from 1 = Sunday.
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }

    /// The first `count` dates on the chosen weekdays, on or after the day of `from`,
    /// each at the start of its day.
    static func dates(count: Int, weekdays: Set<Int>, from: Date, calendar: Calendar) -> [Date] {
        // Without a real weekday the search below never ends.
        guard count > 0, !weekdays.isDisjoint(with: 1...7) else { return [] }
        var result: [Date] = []
        var day = calendar.startOfDay(for: from)
        while result.count < count {
            if weekdays.contains(weekday(of: day, calendar: calendar)) {
                result.append(day)
            }
            // Calendar days, not 86 400 s: a DST day is 23 or 25 hours long.
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            day = calendar.startOfDay(for: next)
        }
        return result
    }
}
