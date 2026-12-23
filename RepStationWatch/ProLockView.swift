import SwiftUI

/// The only screen for a user without Pro.
struct ProLockView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.title3)
                    .foregroundStyle(WatchTheme.lime)
                    .accessibilityHidden(true)
                Text("Apple Watch is part of Rep Station Pro. Unlock it on your iPhone.")
                    .font(WatchTheme.label(16, semibold: true))
                    .foregroundStyle(WatchTheme.chalk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }
}

#Preview {
    ProLockView()
}
