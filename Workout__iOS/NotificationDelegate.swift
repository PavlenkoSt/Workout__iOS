import Foundation
import UserNotifications

/// The app's one notification-center delegate: shows GtG reminders in the foreground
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
        completionHandler(Self.presentationOptions(for: notification.request.identifier))
    }

    /// GtG reminders show as a banner with sound in the foreground. The rest timer stays silent there:
    /// the in-app ring already shows it.
    nonisolated static func presentationOptions(for identifier: String) -> UNNotificationPresentationOptions {
        identifier.hasPrefix(GtgReminders.idPrefix) ? [.banner, .sound] : []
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
