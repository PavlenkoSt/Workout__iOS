import Foundation

extension TrainingDay {
    /// The one day to show for a date. After an iCloud sync two devices can each have a day for the
    /// same date until `StoreMerger` joins them. This picks the day the merger keeps as survivor,
    /// so new exercises go to the day that keeps them (see `StoreMerger.rankedDays(_:)`).
    static func displayDay(among days: [TrainingDay]) -> TrainingDay? {
        StoreMerger.rankedDays(days).first?.day
    }
}
