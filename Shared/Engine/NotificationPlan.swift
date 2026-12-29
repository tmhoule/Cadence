import Foundation

public struct PlannedNotification: Identifiable, Hashable {
    public var id: String
    public var title: String
    public var body: String
    public var date: Date
    public var repeats: Bool
    public var playsSound: Bool

    public init(id: String, title: String, body: String, date: Date, repeats: Bool = false,
                playsSound: Bool = false) {
        self.id = id
        self.title = title
        self.body = body
        self.date = date
        self.repeats = repeats
        self.playsSound = playsSound
    }
}

public enum NotificationPlan {

    /// The set of notifications a countdown should have pending at `now`.
    public static func plan(for countdown: Countdown, now: Date, calendar: Calendar) -> [PlannedNotification] {
        let expiration = CountdownMath.expirationDate(for: countdown, now: now, calendar: calendar)
        var items: [PlannedNotification] = []

        if countdown.notify.atThresholds {
            for threshold in countdown.thresholds {
                let seconds = CountdownMath.thresholdSeconds(for: threshold)
                guard seconds > 0 else { continue }
                let date = expiration.addingTimeInterval(TimeInterval(-seconds))
                guard date > now else { continue }
                items.append(PlannedNotification(
                    id: "cc.\(countdown.id.uuidString).th.\(threshold.id.uuidString)",
                    title: countdown.name,
                    body: "Only \(secondsText(seconds)) left until \(countdown.name) is due.",
                    date: date
                ))
            }
        }

        if countdown.notify.atExpiration {
            if expiration > now {
                items.append(PlannedNotification(
                    id: "cc.\(countdown.id.uuidString).exp",
                    title: countdown.name,
                    body: "It's time — \(countdown.name) expires today.",
                    date: expiration,
                    playsSound: countdown.notify.playsSoundAtExpiration
                ))
            }
        }

        if countdown.notify.periodicAfterExpiration, expiration <= now {
            // A daily 09:00 nudge until the user resets.
            let next = nextNineOClock(after: now, calendar: calendar)
            items.append(PlannedNotification(
                id: "cc.\(countdown.id.uuidString).daily",
                title: countdown.name,
                body: "\(countdown.name) is past due. Take care of it and reset.",
                date: next,
                repeats: true,
                playsSound: countdown.notify.playsSoundAtExpiration
            ))
        }

        return items
    }

    public static func secondsText(_ seconds: Int) -> String {
        let remaining = Remaining(totalSeconds: seconds)
        if remaining.totalSeconds >= 86_400 {
            let days = remaining.value(for: .days)
            return "\(days) \(days == 1 ? "day" : "days")"
        }
        if remaining.totalSeconds >= 3_600 {
            let hours = remaining.value(for: .hours)
            return "\(hours) \(hours == 1 ? "hour" : "hours")"
        }
        let minutes = remaining.value(for: .minutes)
        return "\(minutes) \(minutes == 1 ? "minute" : "minutes")"
    }

    private static func nextNineOClock(after date: Date, calendar: Calendar) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = 9
        components.minute = 0
        var candidate = calendar.date(from: components) ?? date
        if candidate <= date {
            candidate = calendar.date(byAdding: .day, value: 1, to: candidate) ?? candidate
        }
        return candidate
    }
}
