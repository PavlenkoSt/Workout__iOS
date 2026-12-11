import SwiftUI

extension View {
    /// Prominent glass button in the planning colours: an `inverse` fill (ink in light, chalk in
    /// dark) with an `onInverse` label. The app accent is chalk in dark, so the default
    /// white label of `.glassProminent` would be unreadable there.
    func parkProminentButton() -> some View {
        self
            .buttonStyle(.glassProminent)
            .tint(ParkTheme.inverse)
            .foregroundStyle(ParkTheme.onInverse)
    }
}
