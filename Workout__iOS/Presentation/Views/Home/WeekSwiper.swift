import SwiftUI

private let weekRangeFormatter: DateFormatter = {
    let df = DateFormatter()
    df.dateFormat = "MMM d"
    return df
}()

struct WeekSwiper: View {
    @State private var currentWeekOffset = 0

    @Binding var selectedDate: Date
    var trainingDays: [TrainingDay]

    private var mondayOfCurrentWeek: Date {
        let calendar = Calendar.current
        let today = Date().startOfDay
        let weekday = calendar.component(.weekday, from: today)
        let daysFromMonday = (weekday - 2 + 7) % 7
        return calendar.date(byAdding: .day, value: -daysFromMonday, to: today)!
    }

    @ScaledMetric(relativeTo: .title2) private var stripHeight: CGFloat = 84

    /// Training days of the weeks at `offsets` from the week of `monday`, keyed by week offset.
    /// Home passes only the visible week and its two neighbours, so a body pass never touches
    /// the exercises of every training day; each `WeekRow` derives its own ticks.
    static func daysByWeek(_ days: [TrainingDay], monday: Date,
                           offsets: ClosedRange<Int>) -> [Int: [TrainingDay]] {
        let calendar = Calendar.current
        let start = monday.startOfDay
        var result: [Int: [TrainingDay]] = [:]
        for day in days {
            guard let distance = calendar.dateComponents([.day], from: start,
                                                         to: day.date.startOfDay).day else { continue }
            let offset = Int((Double(distance) / 7).rounded(.down))
            guard offsets.contains(offset) else { continue }
            result[offset, default: []].append(day)
        }
        return result
    }

    var body: some View {
        let monday = mondayOfCurrentWeek
        let visibleDays = Self.daysByWeek(
            trainingDays, monday: monday,
            offsets: (currentWeekOffset - 1)...(currentWeekOffset + 1))
        let selectedStart = selectedDate.startOfDay

        VStack(spacing: 2) {
            // Navigation buttons
            WeekSwiperHeader(
                onBackArrowClick: {
                    currentWeekOffset -= 1
                    handleWeekChange(monday: monday)
                },
                onForwardArrowClick: {
                    currentWeekOffset += 1
                    handleWeekChange(monday: monday)
                },
                weekRangeText: { weekRangeText(monday: monday) }
            )

            // Week carousel with TabView
            TabView(
                selection: Binding(
                    get: { currentWeekOffset },
                    set: { newOffset in
                        withAnimation {
                            currentWeekOffset = newOffset
                            handleWeekChange(monday: monday)
                        }
                    }
                )
            ) {
                ForEach(-52...52, id: \.self) { offset in
                    WeekRow(
                        monday: monday,
                        weekOffset: offset,
                        selectedStart: selectedStart,
                        days: visibleDays[offset] ?? [],
                        onSelectDate: { date in selectedDate = date }
                    )
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: stripHeight)
        }
        .padding(.top, 4)
    }

    private func handleWeekChange(monday: Date) {
        let today = Date().startOfDay

        // If viewing current week (offset = 0), select today
        if currentWeekOffset == 0 {
            selectedDate = today
        } else {
            // Otherwise, select Monday of the viewed week
            let offsetMonday = Calendar.current.date(
                byAdding: .day,
                value: currentWeekOffset * 7,
                to: monday
            )!.startOfDay
            selectedDate = offsetMonday
        }
    }

    private func weekRangeText(monday: Date) -> String {
        let calendar = Calendar.current

        // Apply the offset to get the correct week
        let offsetMonday = calendar.date(
            byAdding: .day,
            value: currentWeekOffset * 7,
            to: monday
        )!
        let sunday = calendar.date(byAdding: .day, value: 6, to: offsetMonday)!

        return
            "\(weekRangeFormatter.string(from: offsetMonday)) – \(weekRangeFormatter.string(from: sunday))"
    }
}

/// One week of the strip. It derives the day marks from only its own training days, so
/// SwiftUI re-evaluates a week only when that week's days change.
private struct WeekRow: View {
    let monday: Date
    let weekOffset: Int
    let selectedStart: Date
    let days: [TrainingDay]
    let onSelectDate: (Date) -> Void

    var body: some View {
        let today = Date()
        var marks: [Date: DayMark] = [:]
        for day in days {
            marks[day.date.startOfDay] = HomeSummary.dayMark(for: day, today: today)
        }
        return HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { dayIndex in
                let day = getDayInfo(for: dayIndex, weekOffset: weekOffset, monday: monday)
                DayCard(
                    day: day,
                    isSelected: day.date == selectedStart,
                    onSelectDate: onSelectDate,
                    mark: marks[day.date]
                )
            }
        }
        .padding(.horizontal)
    }

    private func getDayInfo(
        for index: Int,
        weekOffset: Int,
        monday: Date
    ) -> (name: String, number: Int, isToday: Bool, date: Date) {
        let calendar = Calendar.current

        // Add offset weeks and the day index
        let date = calendar.date(
            byAdding: .day,
            value: (weekOffset * 7) + index,
            to: monday
        )!

        let dayName = calendar.shortWeekdaySymbols[
            calendar.component(.weekday, from: date) - 1
        ]
        let dayNumber = calendar.component(.day, from: date)

        // Check if it's today
        let isToday = calendar.isDateInToday(date) && weekOffset == 0

        return (dayName, dayNumber, isToday, date)
    }
}

/// One day column of the week strip: weekday, date, and the status mark of a training day.
struct DayCard: View {
    let day: (name: String, number: Int, isToday: Bool, date: Date)
    let isSelected: Bool
    let onSelectDate: (Date) -> Void
    /// nil when the day has no training.
    let mark: DayMark?

    private static let accessibilityFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "EEEE, d MMMM"
        return df
    }()

    var body: some View {
        Button {
            onSelectDate(day.date)
        } label: {
            VStack(spacing: 4) {
                VStack(spacing: 0) {
                    Text(day.name)
                        .font(ParkTheme.label(.caption, weight: .medium))
                        .foregroundStyle(isSelected ? ParkTheme.onInverse : ParkTheme.secondaryText)
                    Text("\(day.number)")
                        .font(ParkTheme.display(24, relativeTo: .title2))
                        .foregroundStyle(isSelected ? ParkTheme.onInverse : ParkTheme.text)
                    Capsule()
                        .fill(ParkTheme.inverseAccent)
                        .frame(width: 14, height: 3)
                        .opacity(isSelected ? 1 : 0)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ParkTheme.inverse)
                    } else if day.isToday {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ParkTheme.rule, lineWidth: 1.5)
                    }
                }

                DayMarkView(mark: mark)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityFormatter.string(from: day.date))
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var accessibilityValue: String {
        var parts: [String] = []
        if day.isToday { parts.append("Today") }
        switch mark {
        case .completed: parts.append("Training completed")
        case .incomplete: parts.append("Training not completed")
        case .pending: parts.append("Training planned")
        case nil: break
        }
        return parts.joined(separator: ", ")
    }
}

/// Day status under the date. Three shapes, so the status does not rely on colour alone:
/// check in a green disc (completed), orange dot (incomplete), outline ring (pending).
private struct DayMarkView: View {
    let mark: DayMark?

    var body: some View {
        Group {
            switch mark {
            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white, ParkTheme.parkGreen)
            case .incomplete:
                Circle()
                    .fill(ParkTheme.orange)
                    .frame(width: 8, height: 8)
            case .pending:
                Circle()
                    .strokeBorder(ParkTheme.secondaryText, lineWidth: 1.5)
                    .frame(width: 9, height: 9)
            case nil:
                Color.clear
            }
        }
        .frame(height: 11)
        .accessibilityHidden(true)
    }
}

#Preview("Week strip") {
    @Previewable @State var selectedDate = Date()
    VStack {
        WeekSwiper(selectedDate: $selectedDate, trainingDays: [])
        WeekSwiper(selectedDate: $selectedDate, trainingDays: [])
            .background(ParkTheme.ground)
            .environment(\.colorScheme, .dark)
    }
    .background(ParkTheme.ground)
}
