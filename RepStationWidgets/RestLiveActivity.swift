import ActivityKit
import SwiftUI
import WidgetKit

/// The rest countdown on the Lock Screen and in the Dynamic Island.
struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestLockScreenView(
                exerciseName: context.attributes.exerciseName,
                state: context.state,
                isOver: RestActivityStyle.isOver(context.state, isStale: context.isStale)
            )
            .activityBackgroundTint(RestActivityStyle.rubber)
            .activitySystemActionForegroundColor(RestActivityStyle.chalk)
        } dynamicIsland: { context in
            let isOver = RestActivityStyle.isOver(context.state, isStale: context.isStale)
            let station = RestActivityStyle.color(hex: context.state.stationHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestIslandLeading(exerciseName: context.attributes.exerciseName,
                                      stationHex: context.state.stationHex)
                        .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestIslandTrailing(endsAt: context.state.endsAt, isOver: isOver)
                        .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RestIslandBottom(nextLabel: context.state.nextLabel)
                }
            } compactLeading: {
                Image(systemName: "timer")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(station)
            } compactTrailing: {
                RestIslandCompactCountdown(endsAt: context.state.endsAt, isOver: isOver)
            } minimal: {
                Image(systemName: "timer")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(station)
            }
            .keylineTint(station)
        }
    }
}
