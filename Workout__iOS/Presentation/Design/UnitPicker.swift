import SwiftUI

/// Units choice: a caption label above a native segmented picker. The label has the same style
/// as the label of `ParkField`.
struct UnitPicker<Unit: Hashable>: View {
    @Binding var selection: Unit
    let options: [(Unit, String)]

    init(selection: Binding<Unit>, options: [(Unit, String)]) {
        self._selection = selection
        self.options = options
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Units")
                .font(ParkTheme.label(.caption, weight: .semibold))
                .foregroundStyle(ParkTheme.secondaryText)

            Picker("Units", selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].1).tag(options[index].0)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

#Preview("UnitPicker light") {
    UnitPickerPreview().preferredColorScheme(.light)
}

#Preview("UnitPicker dark") {
    UnitPickerPreview().preferredColorScheme(.dark)
}

private struct UnitPickerPreview: View {
    @State private var unit = GoalUnit.reps

    var body: some View {
        UnitPicker(
            selection: $unit,
            options: [GoalUnit.reps, .sec, .min, .km].map { ($0, getGoalUnitName(unit: $0)) }
        )
        .padding(ParkTheme.margin)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ParkTheme.ground)
    }
}
