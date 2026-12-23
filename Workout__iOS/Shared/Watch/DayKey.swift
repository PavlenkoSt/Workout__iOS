import Foundation

/// The `yyyy-MM-dd` name of a training day, the same on the phone and on the watch.
nonisolated enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        formatters.string(for: date, timeZone: calendar.timeZone)
    }

    private static let formatters = FormatterCache()

    /// One formatter per time zone identifier, made on first use. A `DateFormatter` is costly to make,
    /// and the watch and the snapshot builder ask for many keys. The lock makes it safe from any thread.
    private final class FormatterCache: @unchecked Sendable {
        private let lock = NSLock()
        private var byTimeZone: [String: DateFormatter] = [:]

        func string(for date: Date, timeZone: TimeZone) -> String {
            lock.lock()
            defer { lock.unlock() }
            let formatter: DateFormatter
            if let cached = byTimeZone[timeZone.identifier] {
                formatter = cached
            } else {
                formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.calendar = Calendar(identifier: .gregorian)
                formatter.timeZone = timeZone
                formatter.dateFormat = "yyyy-MM-dd"
                byTimeZone[timeZone.identifier] = formatter
            }
            return formatter.string(from: date)
        }
    }
}
