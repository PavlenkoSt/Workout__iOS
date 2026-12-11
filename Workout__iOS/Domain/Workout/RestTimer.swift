import Foundation
import Combine

@MainActor
final class RestTimer: ObservableObject {
    private enum Key {
        static let endsAt = "restTimer.endsAt"
        static let duration = "restTimer.duration"
        static let exerciseName = "restTimer.exerciseName"
    }

    @Published private(set) var endsAt: Date?
    @Published private(set) var duration: Int

    private let defaults: UserDefaults
    private let notifier: RestNotifying
    private let now: () -> Date
    private var exerciseName = ""

    init(defaults: UserDefaults = .standard,
         notifier: RestNotifying = SystemRestNotifier(),
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.notifier = notifier
        self.now = now
        if defaults.object(forKey: Key.endsAt) != nil {
            endsAt = Date(timeIntervalSince1970: defaults.double(forKey: Key.endsAt))
            duration = defaults.integer(forKey: Key.duration)
            exerciseName = defaults.string(forKey: Key.exerciseName) ?? ""
        } else {
            endsAt = nil
            duration = 0
        }
    }

    func start(seconds: Int, exerciseName: String) {
        guard seconds > 0 else {
            stop()
            return
        }
        self.exerciseName = exerciseName
        duration = seconds
        let end = now().addingTimeInterval(TimeInterval(seconds))
        endsAt = end
        persist()
        notifier.schedule(at: end, exerciseName: exerciseName)
    }

    func addTime(_ seconds: Int) {
        guard let end = endsAt else { return }
        let newEnd = end.addingTimeInterval(TimeInterval(seconds))
        endsAt = newEnd
        duration += seconds
        persist()
        notifier.schedule(at: newEnd, exerciseName: exerciseName)
    }

    func stop() {
        endsAt = nil
        duration = 0
        defaults.removeObject(forKey: Key.endsAt)
        defaults.removeObject(forKey: Key.duration)
        defaults.removeObject(forKey: Key.exerciseName)
        exerciseName = ""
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
            defaults.set(exerciseName, forKey: Key.exerciseName)
        }
    }
}
