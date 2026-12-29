import Foundation
import UserNotifications

/// Schedules the notifications a document implies. The plan computation is a
/// pure function (see `NotificationPlan`); this class only talks to the system.
public struct NotificationScheduler {

    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    /// Requests authorization if needed, then (re)schedules every pending
    /// notification for the given document.
    public func scheduleAll(in document: StoreDocument, announcements: [String] = []) {
        let requests = buildRequests(in: document)
        let center = self.center

        // Ask for permission, then replace the whole set of pending requests.
        center.getNotificationSettings(completionHandler: { settings in
            let install = {
                center.removeAllPendingNotificationRequests()
                for request in requests {
                    center.add(request) { _ in }
                }
            }
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                    install()
                }
            } else {
                install()
            }
        })
    }

    /// The set of notification requests the document implies, one per future
    /// event (threshold / expiration / periodic).
    public func buildRequests(in document: StoreDocument) -> [UNNotificationRequest] {
        let now = Date()
        let calendar = Calendar.current
        var requests: [UNNotificationRequest] = []

        for countdown in document.countdowns where !countdown.isPaused {
            let plan = NotificationPlan.plan(for: countdown, now: now, calendar: calendar)
            for item in plan {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = item.playsSound ? .default : nil

                let trigger = trigger(for: item)
                let request = UNNotificationRequest(identifier: item.id,
                                                     content: content,
                                                     trigger: trigger)
                requests.append(request)
            }
        }
        return requests
    }

    private func trigger(for item: PlannedNotification) -> UNNotificationTrigger {
        let calendar = Calendar.current
        if item.repeats {
            // A daily nudge at the same wall-clock time.
            let components = calendar.dateComponents([.hour, .minute], from: item.date)
            return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        }
        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: item.date
        )
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }
}
