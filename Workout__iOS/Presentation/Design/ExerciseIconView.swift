import SwiftUI

/// The exercise-type icon, drawn in a square of `size` points in any colour. Decorative.
struct ExerciseIconView: View {
    let icon: ExerciseIcon
    let size: CGFloat
    let color: Color

    init(_ icon: ExerciseIcon, size: CGFloat, color: Color) {
        self.icon = icon
        self.size = size
        self.color = color
    }

    var body: some View {
        icon.image
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .fontWeight(.bold)
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

#Preview("Exercise icons") {
    HStack(spacing: 16) {
        ForEach(ExerciseIcon.allCases, id: \.self) { icon in
            ExerciseIconView(icon, size: 32, color: ParkTheme.text)
        }
    }
    .padding(ParkTheme.margin)
    .background(ParkTheme.ground)
}
