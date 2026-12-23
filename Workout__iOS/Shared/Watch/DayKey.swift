import Foundation

/// The `yyyy-MM-dd` name of a training day, the same on the phone and on the watch.
nonisolated enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
