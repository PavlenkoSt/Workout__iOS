import Foundation

/// Text and numbers for the Home day plan. Pure functions, no view code.
enum HomeSummary {
    /// Seconds for one rep of a reps exercise.
    static let secondsPerRep = 3
    /// Minutes for one session block (warmup, flexibility, hand balance).
    static let sessionMinutes = 10

    /// About how long the day takes, in minutes.
    /// Each exercise adds sets × (reps × 3 s + rest); a seconds exercise uses reps as seconds;
    /// each session adds 10 min. Rounded to the nearest 5, at least 5. An empty day is 0.
    static func estimatedMinutes(for exercises: [TrainingExercise]) -> Int {
        guard !exercises.isEmpty else { return 0 }
        var seconds = 0
        var sessionCount = 0
        for exercise in exercises {
            switch WorkoutCard.kind(for: exercise.type) {
            case .session:
                sessionCount += 1
            case .seconds:
                seconds += max(exercise.sets, 0) * (exercise.reps + exercise.rest)
            case .reps:
                seconds += max(exercise.sets, 0) * (exercise.reps * secondsPerRep + exercise.rest)
            }
        }
        let minutes = Double(seconds) / 60 + Double(sessionCount * sessionMinutes)
        let rounded = Int((minutes / 5).rounded()) * 5
        return max(rounded, 5)
    }

    /// "4 exercises · about 35 min". A ladder counts as one exercise.
    static func daySummary(for exercises: [TrainingExercise]) -> String {
        let count = WorkoutCard.makeCards(from: exercises).count
        let noun = count == 1 ? "exercise" : "exercises"
        return "\(count) \(noun) · about \(estimatedMinutes(for: exercises)) min"
    }

    /// Row title. A session whose name already ends with "session" drops that word, so the
    /// row does not read "Hand balance session / Session". Display only; stored names stay.
    static func displayTitle(for card: WorkoutCard) -> String {
        displayTitle(name: card.title, structureLine: structureLine(for: card))
    }

    static func displayTitle(name: String, structureLine: String) -> String {
        let suffix = " session"
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard structureLine == "Session",
              trimmed.count > suffix.count,
              trimmed.lowercased().hasSuffix(suffix) else { return name }
        return String(trimmed.dropLast(suffix.count))
    }

    /// Second line of a row: "Ladder 1 → 5 · 6 of 15 reps", "3 × 10 · rest 90 s", "Session".
    static func structureLine(for card: WorkoutCard) -> String {
        switch card.kind {
        case .session:
            return "Session"
        case .reps, .seconds:
            let unit = card.kind == .seconds ? "sec" : "reps"
            if card.isLadder {
                return "\(card.summary) · \(card.doneTotal) of \(card.plannedTotal) \(unit)"
            }
            let shape = card.kind == .seconds ? "\(card.summary) s" : card.summary
            let rest = card.exercises.first?.rest ?? 0
            return rest > 0 ? "\(shape) · rest \(rest) s" : shape
        }
    }

    /// Trailing status of a row: "Done", "3 of 5 rungs", "0 of 3 sets", "Not started".
    static func statusText(for card: WorkoutCard) -> String {
        if card.isComplete { return "Done" }
        let steps = card.steps
        let done = steps.filter(\.isDone).count
        if card.kind == .session {
            return done == 0 ? "Not started" : "\(done) of \(steps.count) sets"
        }
        if card.isLadder {
            // A rung is done when all its sets are done, whatever its set count.
            let rungsDone = card.exercises.filter { $0.setsDone >= $0.sets }.count
            return "\(rungsDone) of \(card.exercises.count) rungs"
        }
        return "\(done) of \(steps.count) sets"
    }

    /// Status mark under a day in the week strip; nil for a day without exercises.
    /// Completed: all sets done. Incomplete: a past day with sets left. Pending: today or later.
    static func dayMark(for day: TrainingDay, today: Date = Date()) -> DayMark? {
        let exercises = day.exercises
        guard !exercises.isEmpty else { return nil }
        if exercises.allSatisfy({ $0.setsDone >= $0.sets }) { return .completed }
        return day.date.startOfDay < today.startOfDay ? .incomplete : .pending
    }

    /// Day marks keyed by start of day. For a date with duplicate days (sync), the mark is
    /// the mark of `TrainingDay.displayDay(among:)`.
    static func dayMarks(for days: [TrainingDay], today: Date = Date()) -> [Date: DayMark] {
        Dictionary(grouping: days) { $0.date.startOfDay }
            .compactMapValues { TrainingDay.displayDay(among: $0).flatMap { dayMark(for: $0, today: today) } }
    }

        /// The exercise that "+1 set" logs: the current rung of a ladder, or the exercise itself.
    static func exerciseToLog(in card: WorkoutCard) -> TrainingExercise? {
        card.currentStep?.exercise
    }

    /// The exercise that "Undo set" reverts: the last one with a logged set.
    static func exerciseToUndo(in card: WorkoutCard) -> TrainingExercise? {
        card.exercises.last(where: { $0.setsDone > 0 })
    }

    /// The exercise that a row tap opens for edit: the current rung, else the first rung.
    static func exerciseToEdit(in card: WorkoutCard) -> TrainingExercise? {
        card.currentStep?.exercise ?? card.exercises.first
    }
}

/// Status of a training day in the week strip.
enum DayMark: Equatable {
    case completed, incomplete, pending
}
