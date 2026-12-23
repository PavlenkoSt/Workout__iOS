import SwiftUI

/// "Add to another day": a calendar from today on, then "Add".
struct PlanDatePickerSheet: View {
    let onPick: (Date) -> Void

    @State private var date: Date

    init(initialDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: Date().startOfDay) ?? Date(),
         onPick: @escaping (Date) -> Void) {
        self.onPick = onPick
        _date = State(initialValue: initialDate)
    }

    var body: some View {
        ParkSheet(title: "Pick a day", confirmTitle: "Add", onConfirm: { onPick(date.startOfDay) }) {
            DatePicker("Day", selection: $date, in: Date().startOfDay..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(ParkTheme.text)
                .accessibilityIdentifier("plan_date_picker")
        }
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        PlanDatePickerSheet(onPick: { _ in })
            .presentationDetents([.large])
    }
}
