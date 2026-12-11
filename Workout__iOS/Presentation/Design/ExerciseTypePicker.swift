import SwiftUI

/// Wrapping grid (3 columns) of 44 pt tiles: type icon plus short name. The selected tile is an
/// inverse slab with on-inverse content. When `isLocked`, only the selected tile shows.
struct ExerciseTypePicker: View {
    @Binding var selection: ExerciseType
    let options: [ExerciseType]
    let isLocked: Bool

    init(selection: Binding<ExerciseType>, options: [ExerciseType], isLocked: Bool) {
        self._selection = selection
        self.options = options
        self.isLocked = isLocked
    }

    static func shortName(for type: ExerciseType) -> String {
        switch type {
        case .dynamic: return "Reps"
        case .staticType: return "Hold"
        case .ladder: return "Ladder"
        case .warmup: return "Warm-up"
        case .handBalanceSession: return "Hand balance"
        case .flexibilitySession: return "Flexibility"
        }
    }

    private var visibleOptions: [ExerciseType] {
        isLocked ? options.filter { $0 == selection } : options
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(visibleOptions, id: \.self) { type in
                tile(for: type)
            }
        }
    }

    private func tile(for type: ExerciseType) -> some View {
        let isSelected = type == selection
        let foreground = isSelected ? ParkTheme.onInverse : ParkTheme.text
        return Button {
            selection = type
        } label: {
            HStack(spacing: 6) {
                ExerciseIconView(ExerciseIcon(type: type), size: 18, color: foreground)
                Text(Self.shortName(for: type))
                    .font(ParkTheme.label(.footnote, weight: .semibold))
                    .foregroundStyle(foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap, maxHeight: ParkTheme.minTap)
            .background(
                isSelected ? ParkTheme.inverse : ParkTheme.surface,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : ParkTheme.rule, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isLocked)
        .accessibilityLabel(Self.shortName(for: type))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("ExerciseTypePicker") {
    @Previewable @State var type: ExerciseType = .dynamic
    ExerciseTypePicker(
        selection: $type,
        options: [.dynamic, .staticType, .ladder, .warmup, .handBalanceSession, .flexibilitySession],
        isLocked: false
    )
    .padding(ParkTheme.margin)
    .background(ParkTheme.ground)
}
