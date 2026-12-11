//
//  DurationText.swift
//  Workout__iOS
//

import Foundation

extension Int {
    /// Formats seconds as "m:ss". Negative values show as "0:00".
    var minutesSeconds: String {
        let value = Swift.max(self, 0)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    /// Formats seconds as "m:ss" below one hour, else "h:mm:ss".
    var elapsedClock: String {
        let value = Swift.max(self, 0)
        guard value >= 3600 else { return value.minutesSeconds }
        return String(format: "%d:%02d:%02d", value / 3600, value % 3600 / 60, value % 60)
    }
}
