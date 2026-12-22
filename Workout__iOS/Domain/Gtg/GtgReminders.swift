import Foundation
import UserNotifications

/// A notification category for one GtG plan: action titles carry the plan's per-set value.
struct GtgReminderCategory: Equatable {
    let id: String
    let logTitle: String
    let snoozeTitle: String
}

/// Local notifications, so reminders can be tested without the system center.
protocol NotificationScheduling {
    func pending(prefix: String) async -> [String]
    func add(id: String, at: Date, title: String, body: String, category: String, userInfo: [String: String])
    func remove(ids: [String])
    /// Replaces every GtG category; categories of other features stay.
    func register(categories: [GtgReminderCategory])
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async
}

/// Plans GtG reminders from `GtgScheduler` and runs the "Log" and "Snooze" notification actions.
final class GtgReminders {
    nonisolated static let idPrefix = "gtg."
    nonisolated static let categoryPrefix = "gtg.reminder."
    nonisolated static let logAction = "gtg.log"
    nonisolated static let snoozeAction = "gtg.snooze"
    nonisolated static let planIDKey = "planID"
    /// Below the system limit of 64, with room for the rest timer.
    static let maxPending = 60
    static let snoozeMinutes = 15

    private struct Request {
        let id: String
        let at: Date
        let title: String
        let body: String
        let category: String
        let userInfo: [String: String]
    }

    private let scheduler: NotificationScheduling
    private let repository: GtgRepository
    private let calendar: Calendar
    private let now: () -> Date
    private var lastReplan: Task<Void, Never>?

    init(scheduler: NotificationScheduling, repository: GtgRepository, calendar: Calendar = .current,
         now: @escaping () -> Date = Date.init) {
        self.scheduler = scheduler
        self.repository = repository
        self.calendar = calendar
        self.now = now
    }

    /// Replaces every pending GtG reminder: today's remaining times and tomorrow's first,
    /// for each active plan with reminders on, earliest first, at most `maxPending`.
    func replan(plans: [GtgPlan], now: Date) async {
        let reminded = plans.filter { $0.isActive && $0.remindersOn }
        // Read the models now; they can change while the work below waits.
        let categories = reminded.map(category(for:))
        let requests = Array(reminded.flatMap { requests(for: $0, now: now) }
            .sorted { ($0.at, $0.id) < ($1.at, $1.id) }
            .prefix(Self.maxPending))

        // One replan at a time, so an older one cannot add its reminders after a newer one.
        let previous = lastReplan
        let task = Task { [scheduler] in
            await previous?.value
            if !reminded.isEmpty, await scheduler.authorizationStatus() == .notDetermined {
                await scheduler.requestAuthorization()
            }
            scheduler.remove(ids: await scheduler.pending(prefix: Self.idPrefix))
            scheduler.register(categories: categories)
            for request in requests {
                scheduler.add(id: request.id, at: request.at, title: request.title, body: request.body,
                              category: request.category, userInfo: request.userInfo)
            }
        }
        lastReplan = task
        await task.value
    }

    /// Re-plans from the stored plans.
    func replanAll() async {
        guard let plans = try? repository.plans() else { return }
        await replan(plans: plans, now: now())
    }

    /// Runs a notification action. Unknown actions and plans are ignored.
    func handle(actionID: String, planID: String) async {
        guard actionID == Self.logAction || actionID == Self.snoozeAction,
              let plans = try? repository.plans(),
              let plan = plans.first(where: { $0.id.uuidString == planID }) else { return }
        let now = now()

        if actionID == Self.logAction {
            try? repository.logSet(plan, value: plan.perSet, at: now)
            await replan(plans: plans, now: now)
        } else {
            let at = now.addingTimeInterval(TimeInterval(Self.snoozeMinutes * 60))
            let done = GtgProgress.setsToday(plan, now: now, calendar: calendar).count
            let request = request(for: plan, at: at, setNumber: done + 1)
            scheduler.add(id: request.id, at: request.at, title: request.title, body: request.body,
                          category: request.category, userInfo: request.userInfo)
        }
    }

    // MARK: - Content

    private func requests(for plan: GtgPlan, now: Date) -> [Request] {
        let today = GtgProgress.setsToday(plan, now: now, calendar: calendar)
        let times = GtgScheduler.reminderTimes(
            windowStart: plan.windowStart, windowEnd: plan.windowEnd, intervalMinutes: plan.intervalMinutes,
            setsToday: today.count, setsGoal: plan.setsGoal, lastSetAt: today.last?.loggedAt,
            now: now, calendar: calendar
        )
        var result = times.enumerated().map { index, at in
            request(for: plan, at: at, setNumber: today.count + index + 1)
        }
        // Tomorrow's first reminder starts the next GtG day even if the app is not opened.
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           let first = GtgScheduler.reminderTimes(
               windowStart: plan.windowStart, windowEnd: plan.windowEnd, intervalMinutes: plan.intervalMinutes,
               setsToday: 0, setsGoal: plan.setsGoal, lastSetAt: nil,
               now: calendar.startOfDay(for: tomorrow), calendar: calendar
           ).first {
            result.append(request(for: plan, at: first, setNumber: 1))
        }
        return result
    }

    private func request(for plan: GtgPlan, at date: Date, setNumber: Int) -> Request {
        let planID = plan.id.uuidString
        let body = plan.unit == .sec
            ? "\(plan.perSet) s easy hold. Not to failure."
            : "\(plan.perSet) easy reps. Not to failure."
        return Request(
            id: "\(Self.idPrefix)\(planID).\(Int(date.timeIntervalSince1970 / 60))",
            at: date,
            title: "\(plan.name) · set \(setNumber) of \(plan.setsGoal)",
            body: body,
            category: Self.categoryPrefix + planID,
            userInfo: [Self.planIDKey: planID]
        )
    }

    private func category(for plan: GtgPlan) -> GtgReminderCategory {
        let log = plan.unit == .sec ? "Log \(plan.perSet) s" : "Log \(plan.perSet)"
        return GtgReminderCategory(id: Self.categoryPrefix + plan.id.uuidString, logTitle: log,
                                   snoozeTitle: "Snooze \(Self.snoozeMinutes) min")
    }
}

/// `NotificationScheduling` on the system notification center.
final class SystemNotificationScheduler: NotificationScheduling {
    private var center: UNUserNotificationCenter { .current() }

    func pending(prefix: String) async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
    }

    func add(id: String, at date: Date, title: String, body: String, category: String, userInfo: [String: String]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = userInfo
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func remove(ids: [String]) {
        guard !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func register(categories: [GtgReminderCategory]) {
        let gtg = categories.map { category in
            UNNotificationCategory(
                identifier: category.id,
                actions: [
                    // No `.foreground`: the set is logged in the background.
                    UNNotificationAction(identifier: GtgReminders.logAction, title: category.logTitle, options: []),
                    UNNotificationAction(identifier: GtgReminders.snoozeAction, title: category.snoozeTitle, options: []),
                ],
                intentIdentifiers: []
            )
        }
        let center = center
        center.getNotificationCategories { existing in
            let others = existing.filter { !$0.identifier.hasPrefix(GtgReminders.categoryPrefix) }
            center.setNotificationCategories(others.union(gtg))
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }
}
