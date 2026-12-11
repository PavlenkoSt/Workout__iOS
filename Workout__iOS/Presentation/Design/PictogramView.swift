import SwiftUI

/// One authored Street Park pictogram, template-rendered in any colour. Decorative.
struct PictogramView: View {
    let pictogram: Pictogram
    let size: CGFloat
    let color: Color

    init(_ pictogram: Pictogram, size: CGFloat, color: Color) {
        self.pictogram = pictogram
        self.size = size
        self.color = color
    }

    var body: some View {
        Image(pictogram.assetName)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

private struct PictogramGrid: View {
    let foreground: Color

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 16) {
            ForEach(Pictogram.allCases, id: \.self) { picto in
                VStack(spacing: 6) {
                    PictogramView(picto, size: 72, color: foreground)
                    HStack(spacing: 8) {
                        PictogramView(picto, size: 24, color: foreground)
                        Text(picto.rawValue)
                            .font(ParkTheme.label(.caption, weight: .semibold))
                            .foregroundStyle(ParkTheme.secondaryText)
                    }
                }
            }
        }
        .padding(ParkTheme.margin)
        .background(ParkTheme.ground)
    }
}

#Preview("Pictograms light") {
    PictogramGrid(foreground: ParkTheme.text)
        .environment(\.colorScheme, .light)
}

#Preview("Pictograms dark") {
    PictogramGrid(foreground: ParkTheme.text)
        .environment(\.colorScheme, .dark)
}
