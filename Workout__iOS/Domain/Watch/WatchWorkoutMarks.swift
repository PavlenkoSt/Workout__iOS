import Foundation

/// Days with a workout recorded on the watch, so the phone does not export a second one to Health.
/// A started workout marks its day for 6 h; a recorded one for 30 days.
final class WatchWorkoutMarks {
    static let defaultsKey = "watch.workoutDays"
    static let startedLifetime: TimeInterval = 6 * 3600
    static let recordedLifetime: TimeInterval = 30 * 86_400

    private static let atKey = "at"
    private static let recordedKey = "recorded"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func markStarted(dayKey: String, at date: Date) {
        var marks = load(now: date)
        // A recorded workout keeps its longer mark.
        if marks[dayKey]?.recorded == true { return }
        marks[dayKey] = Mark(at: date, recorded: false)
        store(marks)
    }

    func markRecorded(dayKey: String, at date: Date) {
        var marks = load(now: date)
        marks[dayKey] = Mark(at: date, recorded: true)
        store(marks)
    }

    func isRecordedOnWatch(dayKey: String, now: Date) -> Bool {
        guard let mark = load(now: now)[dayKey] else { return false }
        return mark.isValid(now: now)
    }

    private struct Mark {
        let at: Date
        let recorded: Bool

        func isValid(now: Date) -> Bool {
            now.timeIntervalSince(at) < (recorded ? WatchWorkoutMarks.recordedLifetime : WatchWorkoutMarks.startedLifetime)
        }
    }

    /// Marks that are still valid at `now`.
    private func load(now: Date) -> [String: Mark] {
        let raw = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        var marks: [String: Mark] = [:]
        for (key, value) in raw {
            guard let entry = value as? [String: Any], let at = entry[Self.atKey] as? Date else { continue }
            let mark = Mark(at: at, recorded: entry[Self.recordedKey] as? Bool ?? false)
            if mark.isValid(now: now) { marks[key] = mark }
        }
        return marks
    }

    private func store(_ marks: [String: Mark]) {
        let raw = marks.mapValues { [Self.atKey: $0.at, Self.recordedKey: $0.recorded] as [String: Any] }
        defaults.set(raw, forKey: Self.defaultsKey)
    }
}
