import SwiftUI

/// Rules and text of the "Which days?" sheet. Weekdays are 1 = Monday … 7 = Sunday, as in
/// `ProgramScheduler`.
enum ProgramDaysSelection {
    /// Spread days with rest between them: 2 → Tue, Fri; 3 → Mon, Wed, Fri; 4 → Mon, Tue, Thu, Fri.
    static func defaultWeekdays(daysPerWeek: Int) -> Set<Int> {
        switch daysPerWeek {
        case ...1: return [1]
        case 2: return [2, 5]
        case 3: return [1, 3, 5]
        case 4: return [1, 2, 4, 5]
        case 5: return [1, 2, 3, 4, 5]
        case 6: return [1, 2, 3, 4, 5, 6]
        default: return Set(1...7)
        }
    }

    /// True when exactly `daysPerWeek` real weekdays are chosen.
    static func isValid(_ weekdays: Set<Int>, daysPerWeek: Int) -> Bool {
        weekdays.isSubset(of: 1...7) && weekdays.count == daysPerWeek
    }

    /// The note under the dates when some of them already have exercises; nil when none has.
    static func note(daysWithPlan: Int) -> String? {
        switch daysWithPlan {
        case ...0: return nil
        case 1: return "1 day already has a plan. The program is added after it."
        default: return "\(daysWithPlan) days already have a plan. The program is added after it."
        }
    }

    static func subtitle(daysPerWeek: Int) -> String {
        "Pick \(daysPerWeek) days. You can move a day later."
    }

    static func startTitle(sessionCount: Int) -> String {
        "Start · \(sessionCount) \(sessionCount == 1 ? "workout" : "workouts")"
    }

    static func replaceQuestion(current: String, new: String) -> String {
        "Stop \(current) and start \(new)?"
    }

    /// "Today, Wed 23" for today, else "Mon 1 Feb". English names whatever the device language,
    /// like the rest of the UI.
    static func dateText(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_GB")
        if calendar.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "EEE d"
            return "Today, \(formatter.string(from: date))"
        }
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }

    static let weekdayTitles: [(weekday: Int, title: String)] = [
        (1, "Mon"), (2, "Tue"), (3, "Wed"), (4, "Thu"), (5, "Fri"), (6, "Sat"), (7, "Sun"),
    ]
}

/// "Which days?": seven weekday toggles, the start and end dates, a note when some dates
/// already have a plan, and the confirm button. Task 6 reuses it for "Move days" with the
/// current weekdays and its own confirm title.
struct ProgramDaysSheet: View {
    let program: Program
    let initialWeekdays: Set<Int>
    /// The dates for a valid choice of weekdays; nil when it cannot be read.
    let preview: (Set<Int>) -> ProgramStartPreview?
    /// The confirm title for a preview; the default is "Start · <sessions> workouts".
    var confirmTitle: ((ProgramStartPreview?) -> String)?
    let onConfirm: (Set<Int>) -> Void

    @State private var weekdays: Set<Int>
    @State private var current: ProgramStartPreview?

    init(program: Program, initialWeekdays: Set<Int>? = nil,
         preview: @escaping (Set<Int>) -> ProgramStartPreview?,
         confirmTitle: ((ProgramStartPreview?) -> String)? = nil,
         onConfirm: @escaping (Set<Int>) -> Void) {
        self.program = program
        let start = initialWeekdays ?? ProgramDaysSelection.defaultWeekdays(daysPerWeek: program.daysPerWeek)
        self.initialWeekdays = start
        self.preview = preview
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        _weekdays = State(initialValue: start)
    }

    private var isValid: Bool {
        ProgramDaysSelection.isValid(weekdays, daysPerWeek: program.daysPerWeek)
    }

    private var title: String {
        confirmTitle?(current) ?? ProgramDaysSelection.startTitle(sessionCount: program.sessionCount)
    }

    var body: some View {
        ParkSheet(title: "Which days?", confirmTitle: title, confirmEnabled: isValid && current != nil,
                  onConfirm: { onConfirm(weekdays) }) {
            Text(ProgramDaysSelection.subtitle(daysPerWeek: program.daysPerWeek))
                .font(ParkTheme.label(.subheadline))
                .foregroundStyle(ParkTheme.secondaryText)
                .padding(.top, -ParkTheme.grid)

            weekdayToggles
            datesBox

            if isValid, let note = current.flatMap({ ProgramDaysSelection.note(daysWithPlan: $0.daysWithPlan) }) {
                Label(note, systemImage: "info.circle")
                    .font(ParkTheme.label(.footnote, weight: .medium))
                    .foregroundStyle(ParkTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("program_days_note")
            }
        }
        .onChange(of: weekdays, initial: true) { _, chosen in
            current = ProgramDaysSelection.isValid(chosen, daysPerWeek: program.daysPerWeek)
                ? preview(chosen) : nil
        }
    }

    private var weekdayToggles: some View {
        HStack(spacing: 6) {
            ForEach(ProgramDaysSelection.weekdayTitles, id: \.weekday) { day in
                let isOn = weekdays.contains(day.weekday)
                Button {
                    if isOn { weekdays.remove(day.weekday) } else { weekdays.insert(day.weekday) }
                } label: {
                    Text(day.title)
                        .font(ParkTheme.label(.subheadline, weight: .semibold))
                        .foregroundStyle(isOn ? ParkTheme.onInverse : ParkTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: ParkTheme.minTap)
                        .background(isOn ? ParkTheme.inverse : ParkTheme.surface,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            if !isOn {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ParkTheme.rule, lineWidth: 1)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.accessibilityName(day.weekday))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("weekday_\(day.weekday)")
            }
        }
        // Seven fixed columns: past this size the names no longer fit.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: weekdays)
    }

    private var datesBox: some View {
        VStack(spacing: 0) {
            dateRow("Start", value: current.flatMap(\.dates.first).map { ProgramDaysSelection.dateText($0) })
            Rectangle().fill(ParkTheme.rule).frame(height: 1)
            dateRow("Ends", value: current?.endDate.map { ProgramDaysSelection.dateText($0) })
        }
        .padding(.horizontal, ParkTheme.margin)
        .background(ParkTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func dateRow(_ label: String, value: String?) -> some View {
        HStack {
            Text(label)
                .font(ParkTheme.label(.body))
                .foregroundStyle(ParkTheme.text)
            Spacer(minLength: ParkTheme.grid)
            Text(value ?? "—")
                .font(ParkTheme.label(.body, weight: .semibold))
                .foregroundStyle(value == nil ? ParkTheme.secondaryText : ParkTheme.text)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }

    private static func accessibilityName(_ weekday: Int) -> String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][weekday - 1]
    }
}

#Preview("Which days?") {
    let program = ProgramCatalog.programs[0]
    Color.clear.sheet(isPresented: .constant(true)) {
        ProgramDaysSheet(
            program: program,
            preview: { days in
                ProgramStartPreview(
                    dates: ProgramScheduler.dates(count: program.sessionCount, weekdays: days,
                                                  from: Date(), calendar: .current),
                    daysWithPlan: 1)
            },
            onConfirm: { _ in }
        )
        .presentationDetents([.medium])
    }
}
