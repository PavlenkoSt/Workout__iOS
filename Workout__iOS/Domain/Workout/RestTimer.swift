import Foundation
import Combine

@MainActor
final class RestTimer: ObservableObject {
    private enum Key {
        static let endsAt = "restTimer.endsAt"
        static let duration = "restTimer.duration"
        static let dayKey = "restTimer.dayKey"
    }

    @Published private(set) var endsAt: Date?
    @Published private(set) var duration: Int
    /// `DayKey` of the training day whose set started the rest; nil for a rest saved by an
    /// older version or started without a day.
    private(set) var dayKey: String?

    private let defaults: UserDefaults
    private let notifier: RestNotifying
    private let now: () -> Date

    init(defaults: UserDefaults = .standard,
         notifier: RestNotifying = SystemRestNotifier(),
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.notifier = notifier
        self.now = now
        if defaults.object(forKey: Key.endsAt) != nil {
            endsAt = Date(timeIntervalSince1970: defaults.double(forKey: Key.endsAt))
            duration = defaults.integer(forKey: Key.duration)
            dayKey = defaults.string(forKey: Key.dayKey)
        } else {
            endsAt = nil
            duration = 0
        }
    }

    func start(seconds: Int, exerciseName: String, dayKey: String? = nil) {
        guard seconds > 0 else {
            stop()
            return
        }
        duration = seconds
        self.dayKey = dayKey
        let end = now().addingTimeInterval(TimeInterval(seconds))
        endsAt = end
        persist()
        notifier.schedule(at: end, exerciseName: exerciseName)
    }

    func stop() {
        endsAt = nil
        duration = 0
        defaults.removeObject(forKey: Key.endsAt)
        defaults.removeObject(forKey: Key.duration)
        dayKey = nil
        defaults.removeObject(forKey: Key.dayKey)
        // Clears the key that older versions saved.
        defaults.removeObject(forKey: "restTimer.exerciseName")
        notifier.cancel()
    }

    func remaining(at date: Date) -> Int {
        guard let endsAt else { return 0 }
        return max(0, Int(ceil(endsAt.timeIntervalSince(date))))
    }

    func isRunning(at date: Date) -> Bool {
        endsAt != nil && remaining(at: date) > 0
    }

    private func persist() {
        if let endsAt {
            defaults.set(endsAt.timeIntervalSince1970, forKey: Key.endsAt)
            defaults.set(duration, forKey: Key.duration)
            defaults.set(dayKey, forKey: Key.dayKey)
        }
    }
}
