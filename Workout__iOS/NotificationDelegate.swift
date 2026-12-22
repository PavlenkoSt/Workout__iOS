import Foundation
import UserNotifications

/// The app's one notification-center delegate: shows GtG and rest notifications in the foreground
/// and routes the GtG "Log" and "Snooze" actions to `GtgReminders`.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    /// Set at launch, before any action can arrive.
    var reminders: GtgReminders?

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionID = response.actionIdentifier
        let planID = response.notification.request.content.userInfo[GtgReminders.planIDKey] as? String
        guard actionID == GtgReminders.logAction || actionID == GtgReminders.snoozeAction, let planID else {
            completionHandler()
            return
        }
        // The system suspends the app after the handler is called, so call it after the work.
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            await self.reminders?.handle(actionID: actionID, planID: planID)
            done()
        }
    }
}
