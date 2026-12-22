import SwiftUI
import UserNotifications

/// "New GtG plan" and "Edit GtG plan": exercise, unit, optional max (fills per set at 50 %),
/// per set, sets per day, and reminders with a window and an interval.
struct GtgPlanSheet: View {
    var planToEdit: GtgPlan?
    var onSubmit: (GtgPlanFields) -> Void = { _ in }
    /// Read on appear: when notifications are denied, a line under the Reminders toggle says so.
    var authorizationStatus: () async -> UNAuthorizationStatus = {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static let windowMessage = "End must be later than start"
    static let setsMessage = "From 1 to 30"

    @State private var name = ""
    @State private var unit: GtgUnit = .reps
    @State private var max = ""
    @State private var perSet = ""
    @State private var setsGoal = "8"
    @State private var remindersOn = false
    @State private var windowStart = 540
    @State private var windowEnd = 1200
    @State private var interval = 60
    @State private var notificationsDenied = false

    @State private var nameError: String?
    @State private var maxError: String?
    @State private var perSetError: String?
    @State private var setsError: String?

    private var unitWord: String { unit == .sec ? "s" : "reps" }

    private var windowIsValid: Bool { !remindersOn || windowEnd > windowStart }

    private func validateAndSubmit() {
        let validName = FormValidation.name(name)
        let validPerSet = FormValidation.positiveInt(perSet)
        let validSets = FormValidation.positiveInt(setsGoal).flatMap {
            GtgViewModel.setsGoalRange.contains($0) ? $0 : nil
        }
        let validMax = max.isEmpty ? nil : FormValidation.positiveInt(max)

        nameError = validName == nil ? FormValidation.emptyMessage : nil
        perSetError = validPerSet == nil ? FormValidation.positiveMessage : nil
        setsError = validSets == nil ? Self.setsMessage : nil
        maxError = !max.isEmpty && validMax == nil ? FormValidation.positiveMessage : nil

        guard let validName, let validPerSet, let validSets, maxError == nil, windowIsValid else { return }
        onSubmit(GtgPlanFields(
            name: validName, unit: unit, max: validMax, perSet: validPerSet, setsGoal: validSets,
            remindersOn: remindersOn, windowStart: windowStart, windowEnd: windowEnd, interval: interval
        ))
    }

    private func fill(from plan: GtgPlan) {
        name = plan.name
        unit = plan.unit
        max = plan.maxValue.map(String.init) ?? ""
        perSet = String(plan.perSet)
        setsGoal = String(plan.setsGoal)
        remindersOn = plan.remindersOn
        windowStart = plan.windowStart
        windowEnd = plan.windowEnd
        interval = GtgViewModel.intervals.contains(plan.intervalMinutes) ? plan.intervalMinutes : 60
    }

    var body: some View {
        ParkSheet(
            title: planToEdit != nil ? "Edit GtG plan" : "New GtG plan",
            confirmTitle: planToEdit != nil ? "Update" : "Create",
            confirmEnabled: windowIsValid,
            onConfirm: validateAndSubmit
        ) {
            ParkField(
                "Exercise",
                text: $name,
                error: $nameError,
                onValueChange: { newValue in
                    nameError = FormValidation.name(newValue) == nil ? FormValidation.emptyMessage : nil
                }
            )

            UnitPicker(selection: $unit, options: [(GtgUnit.reps, "Reps"), (.sec, "Sec")])
                .padding(.bottom, ParkTheme.grid)

            HStack(alignment: .top, spacing: 12) {
                numberField("Your max (optional)", text: $max, error: $maxError) { newValue in
                    guard let value = FormValidation.positiveInt(newValue) else {
                        maxError = newValue.isEmpty ? nil : FormValidation.positiveMessage
                        return
                    }
                    maxError = nil
                    perSet = String(GtgProgress.perSet(fromMax: value))
                    perSetError = nil
                }
                numberField("Per set, \(unitWord)", text: $perSet, error: $perSetError) { newValue in
                    perSetError = newValue.isEmpty || FormValidation.positiveInt(newValue) != nil
                        ? nil : FormValidation.positiveMessage
                }
            }

            numberField("Sets per day", text: $setsGoal, error: $setsError) { newValue in
                let value = Int(newValue) ?? 0
                setsError = newValue.isEmpty || GtgViewModel.setsGoalRange.contains(value) ? nil : Self.setsMessage
            }

            reminders
        }
        .onAppear {
            if let planToEdit { fill(from: planToEdit) }
        }
        .task {
            notificationsDenied = await authorizationStatus() == .denied
        }
    }

    private func numberField(_ label: String, text: Binding<String>, error: Binding<String?>,
                             onChange: @escaping (String) -> Void) -> some View {
        ParkField(label, text: text, error: error, keyboard: .numberPad,
                  inputFilter: { String($0.filter(\.isNumber).prefix(4)) }, onValueChange: onChange)
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $remindersOn) {
                Text("Reminders")
                    .font(ParkTheme.label(.body, weight: .semibold))
                    .foregroundStyle(ParkTheme.text)
            }
            .tint(ParkTheme.parkGreen)
            .frame(minHeight: ParkTheme.minTap)
            // The scroll view clips at the content edge; the switch's glass knob grows past it.
            .padding(.trailing, 4)

            if remindersOn && notificationsDenied {
                Text("Notifications are off in Settings.")
                    .font(ParkTheme.label(.footnote))
                    .foregroundStyle(ParkTheme.secondaryText)
            }

            if remindersOn {
                VStack(alignment: .leading, spacing: 0) {
                    timeRow("From", minutes: $windowStart)
                    Divider().overlay(ParkTheme.rule)
                    timeRow("To", minutes: $windowEnd)
                }
                .padding(.horizontal, 12)
                .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(windowIsValid ? ParkTheme.rule : Color(.systemRed), lineWidth: 1)
                )

                Text(windowIsValid ? " " : Self.windowMessage)
                    .font(ParkTheme.label(.caption))
                    .foregroundStyle(Color(.systemRed))
                    .opacity(windowIsValid ? 0 : 1)
                    .accessibilityHidden(windowIsValid)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Every, min")
                        .font(ParkTheme.label(.caption, weight: .semibold))
                        .foregroundStyle(ParkTheme.secondaryText)
                    Picker("Every, min", selection: $interval) {
                        ForEach(GtgViewModel.intervals, id: \.self) { minutes in
                            Text("\(minutes)").tag(minutes)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private func timeRow(_ label: String, minutes: Binding<Int>) -> some View {
        DatePicker(selection: Self.timeBinding(minutes), displayedComponents: .hourAndMinute) {
            Text(label)
                .font(ParkTheme.label(.body))
                .foregroundStyle(ParkTheme.text)
        }
        .frame(minHeight: 50)
    }

    /// Minutes from midnight as a time of today, for `DatePicker`.
    static func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return Binding(
            get: { calendar.date(byAdding: .minute, value: minutes.wrappedValue, to: today) ?? today },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

#Preview("GtgPlanSheet light") {
    GtgPlanSheet().preferredColorScheme(.light)
}

#Preview("GtgPlanSheet dark") {
    GtgPlanSheet().preferredColorScheme(.dark)
}
