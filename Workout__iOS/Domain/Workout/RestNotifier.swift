import Foundation
import UserNotifications

nonisolated protocol RestNotifying {
    func schedule(at date: Date, exerciseName: String)
    func cancel()
}

nonisolated final class SystemRestNotifier: RestNotifying {
    private static let identifier = "rest-timer"

    func schedule(at date: Date, exerciseName: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }

        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        content.body = "Time for your next set of \(exerciseName)."
        content.sound = .default

        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.add(request)
    }

    func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }
}
