import SwiftUI

/// Concrete-like ground: a base colour with deterministic speckles drawn in a Canvas (no raster asset).
struct SpeckleGround: View {
    let base: Color
    let speck: Color
    let density: Double

    init(base: Color, speck: Color, density: Double = 0.06) {
        self.base = base
        self.speck = speck
        self.density = density
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
            let area = Double(size.width * size.height)
            // density = share of 1pt cells that carry a speck, divided by 4 to keep the surface calm.
            let count = Int(area * density / 4)
            var rng = SplitMix64(seed: 0x5EED_C0DE)
            for _ in 0..<count {
                let x = CGFloat(rng.nextUnit()) * size.width
                let y = CGFloat(rng.nextUnit()) * size.height
                let radius = CGFloat(0.4 + rng.nextUnit() * 0.8)
                let opacity = 0.25 + rng.nextUnit() * 0.5
                let rect = CGRect(x: x, y: y, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(speck.opacity(opacity)))
            }
        }
        .accessibilityHidden(true)
        .ignoresSafeArea()
    }
}

/// Small deterministic generator so seeded patterns (speckles, chalk jitter) never change between renders.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}

#Preview("Light ground") {
    SpeckleGround(base: ParkTheme.ground, speck: ParkTheme.steel)
        .environment(\.colorScheme, .light)
}

#Preview("Dark ground") {
    SpeckleGround(base: ParkTheme.rubber, speck: ParkTheme.chalk, density: 0.04)
        .environment(\.colorScheme, .dark)
}
