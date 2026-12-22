import SwiftUI

// Views of the rest Live Activity. Compiled into the app (for rendering tests) and into the
// RepStationWidgets extension. Plain SwiftUI only: the extension cannot see app UI code.

/// Street Park values the rest activity needs, copied from ParkTheme (the extension cannot import it).
enum RestActivityStyle {
    static let rubber = color(hex: "141414")
    static let chalk = color(hex: "E9E7E1")
    /// Secondary text on rubber (ParkTheme.secondaryText, dark).
    static let chalkSecondary = color(hex: "A9AEB3")
    static let lime = color(hex: "C8F031")

    static func anton(_ size: CGFloat) -> Font { .custom("Anton-Regular", fixedSize: size) }
    static func archivo(_ size: CGFloat, semibold: Bool = false) -> Font {
        .custom(semibold ? "Archivo-SemiBold" : "Archivo-Medium", fixedSize: size)
    }

    /// "RRGGBB" (an optional leading "#" is allowed) to a colour; lime when it does not parse.
    static func color(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
            return Color(red: 200 / 255, green: 240 / 255, blue: 49 / 255)
        }
        return Color(red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }

    /// True when the rest has run out: the system marked the content stale, or its end has passed.
    static func isOver(_ state: RestActivityAttributes.ContentState, isStale: Bool, now: Date = Date()) -> Bool {
        isStale || state.endsAt <= now
    }
}

/// The countdown, or "Rest over" once the rest has run out.
struct RestCountdown: View {
    let endsAt: Date
    let isOver: Bool
    let size: CGFloat
    var overSize: CGFloat?

    var body: some View {
        if isOver {
            Text("Rest over")
                .textCase(.uppercase)
                .font(RestActivityStyle.anton(overSize ?? size))
                .foregroundStyle(RestActivityStyle.lime)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            // The range must not be empty: endsAt can pass between the check and the render.
            let start = min(Date(), endsAt)
            Text(timerInterval: start...endsAt, countsDown: true)
                .font(RestActivityStyle.anton(size))
                .monospacedDigit()
                .foregroundStyle(RestActivityStyle.chalk)
                .lineLimit(1)
        }
    }
}

/// Lock Screen banner: station bar, exercise name, countdown, what comes next.
struct RestLockScreenView: View {
    let exerciseName: String
    let state: RestActivityAttributes.ContentState
    let isOver: Bool

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(RestActivityStyle.color(hex: state.stationHex))
                .frame(width: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(exerciseName)
                    .font(RestActivityStyle.archivo(15, semibold: true))
                    .foregroundStyle(RestActivityStyle.chalk)
                    .lineLimit(1)
                RestCountdown(endsAt: state.endsAt, isOver: isOver, size: 44, overSize: 36)
                Text(state.nextLabel)
                    .font(RestActivityStyle.archivo(13))
                    .foregroundStyle(RestActivityStyle.chalkSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "timer")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(RestActivityStyle.color(hex: state.stationHex))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, 18)
    }
}

/// Expanded Dynamic Island, leading region: station bar and exercise name.
struct RestIslandLeading: View {
    let exerciseName: String
    let stationHex: String

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(RestActivityStyle.color(hex: stationHex))
                .frame(width: 5, height: 28)
            Text(exerciseName)
                .font(RestActivityStyle.archivo(15, semibold: true))
                .foregroundStyle(RestActivityStyle.chalk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 4)
    }
}

/// Expanded Dynamic Island, trailing region: the countdown.
struct RestIslandTrailing: View {
    let endsAt: Date
    let isOver: Bool

    var body: some View {
        RestCountdown(endsAt: endsAt, isOver: isOver, size: 34, overSize: 24)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 120, alignment: .trailing)
            .padding(.trailing, 4)
    }
}

/// Expanded Dynamic Island, bottom region: what comes next.
struct RestIslandBottom: View {
    let nextLabel: String

    var body: some View {
        Text(nextLabel)
            .font(RestActivityStyle.archivo(14))
            .foregroundStyle(RestActivityStyle.chalkSecondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// Compact Dynamic Island, trailing: the countdown at a fixed width, so the island does not
/// stretch to the full width that a timer text asks for.
struct RestIslandCompactCountdown: View {
    let endsAt: Date
    let isOver: Bool

    var body: some View {
        if isOver {
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(RestActivityStyle.lime)
                .accessibilityLabel("Rest over")
        } else {
            Text(timerInterval: min(Date(), endsAt)...endsAt, countsDown: true)
                .font(RestActivityStyle.anton(16))
                .monospacedDigit()
                .foregroundStyle(RestActivityStyle.chalk)
                .multilineTextAlignment(.trailing)
                .frame(width: 44, alignment: .trailing)
        }
    }
}
