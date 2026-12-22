import ActivityKit
import Foundation

/// The rest countdown on the Lock Screen and in the Dynamic Island.
/// Compiled into the app and into the RepStationWidgets extension; keep it free of app code.
nonisolated struct RestActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        /// When the rest ends; the countdown runs to this date.
        var endsAt: Date
        /// "Next: 4 reps", "Next: 45 s hold", "Next: Dips" or "Last set done".
        var nextLabel: String
        /// Station colour of the card that started the rest, as "RRGGBB".
        var stationHex: String
    }

    var exerciseName: String
}
