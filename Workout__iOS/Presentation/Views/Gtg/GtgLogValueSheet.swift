import SwiftUI

/// Logs one GtG set with a value other than the plan's per-set value (long press on "+").
struct GtgLogValueSheet: View {
    let plan: GtgPlan
    var onLog: (Int) -> Void = { _ in }

    @State private var value = ""
    @State private var error: String?

    private func submit() {
        guard let valid = FormValidation.positiveInt(value) else {
            error = FormValidation.positiveMessage
            return
        }
        GtgHaptic.logged()
        onLog(valid)
    }

    var body: some View {
        ParkSheet(title: "Log \(plan.name)", confirmTitle: "Log", onConfirm: submit) {
            ParkField(
                plan.unit == .sec ? "Seconds" : "Reps",
                text: $value,
                error: $error,
                keyboard: .numberPad,
                inputFilter: { String($0.filter(\.isNumber).prefix(4)) },
                onValueChange: { newValue in
                    error = newValue.isEmpty || FormValidation.positiveInt(newValue) != nil
                        ? nil : FormValidation.positiveMessage
                }
            )
        }
        .onAppear { value = String(plan.perSet) }
    }
}

#Preview("GtgLogValueSheet") {
    GtgLogValueSheet(plan: GtgPlan(name: "Pull-ups", unit: .reps, perSet: 5))
}
