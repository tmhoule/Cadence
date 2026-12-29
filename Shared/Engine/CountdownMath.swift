import Foundation

// MARK: - Remaining

/// A duration expressed in whole seconds, with helpers to present it.
public struct Remaining {
    public let totalSeconds: Int

    public init(totalSeconds: Int) {
        self.totalSeconds = max(0, totalSeconds)
    }

    public var isZero: Bool { totalSeconds == 0 }

    /// The unit we present prominently. The final full day is shown in hours
    /// (24 hours), and the final full hour in minutes (60 minutes), so the
    /// countdown becomes more precise as its deadline approaches.
    public var primaryUnit: TimeUnit {
        if totalSeconds > 86_400 { return .days }
        if totalSeconds > 3_600 { return .hours }
        return .minutes
    }

    public var primaryValue: Int {
        switch primaryUnit {
        case .years: return totalSeconds / 31_536_000
        case .months: return totalSeconds / 2_592_000
        case .weeks: return totalSeconds / 604_800
        case .days: return totalSeconds / 86_400
        case .hours: return totalSeconds / 3_600
        case .minutes: return totalSeconds / 60
        }
    }

    public func value(for unit: TimeUnit) -> Int {
        switch unit {
        case .minutes: return totalSeconds / 60
        case .hours: return totalSeconds / 3_600
        case .days: return totalSeconds / 86_400
        case .weeks: return totalSeconds / 604_800
        case .months: return totalSeconds / 2_592_000
        case .years: return totalSeconds / 31_536_000
        }
    }

    public var isPast: Bool { totalSeconds == 0 }
}

// MARK: - Snapshot

/// Everything the UI needs to render one countdown at a moment in time.
public struct CycleSnapshot {
    public var remaining: Remaining
    public var overdue: Remaining
    public var expired: Bool
    public var fraction: Double          // 0...1 of the period remaining
    public var tone: StatusTone
    public var toneName: String
    public var valueText: String
    public var unitText: String
}

// MARK: - Math

public enum CountdownMath {

    /// The next expiration computed from the current schedule.
    public static func expirationDate(for countdown: Countdown, now: Date, calendar: Calendar) -> Date {
        switch countdown.schedule.mode {
        case .recurring:
            // A cadence runs one cycle unless Auto-reset is enabled. This lets
            // an ordinary cadence reach zero and continue overdue, while an
            // auto-reset cadence rolls into its next full cycle at expiry.
            if countdown.isAutoResetEnabled {
                return nextOccurrence(after: now, of: countdown.schedule, in: calendar)
            }
            return advance(countdown.schedule.anchor, by: countdown.schedule.period, calendar: calendar)
        case .byDate:
            let target = countdown.schedule.byDate ?? countdown.schedule.anchor
            guard countdown.isAutoResetEnabled, target <= now else { return target }
            // Fixed-date cadences can opt into the same advancing behavior as
            // recurring ones. The stored target remains the original anchor.
            return nextOccurrence(after: now,
                                  of: Schedule(mode: .recurring,
                                               period: countdown.schedule.period,
                                               anchor: target),
                                  in: calendar)
        }
    }

    /// The first occurrence of a recurring schedule that is strictly after `date`.
    static func nextOccurrence(after date: Date, of schedule: Schedule, in calendar: Calendar) -> Date {
        var candidate = schedule.anchor
        // Guard against a pathological period (or a zero/invalid amount) looping forever.
        var guardCount = 0
        while candidate <= date {
            let advanced = advance(candidate, by: schedule.period, calendar: calendar)
            if advanced <= candidate { break }
            candidate = advanced
            guardCount += 1
            if guardCount > 100_000 { break }
        }
        return candidate
    }

    /// The latest occurrence of a recurring schedule that is at or before `date`.
    /// If the anchor itself is after `date` (the schedule has not started yet),
    /// returns the anchor.
    static func previousOccurrence(before date: Date, of schedule: Schedule, in calendar: Calendar) -> Date {
        var candidate = schedule.anchor
        if candidate > date { return candidate }
        var guardCount = 0
        while true {
            let advanced = advance(candidate, by: schedule.period, calendar: calendar)
            if advanced <= candidate || advanced > date { break }
            candidate = advanced
            guardCount += 1
            if guardCount > 100_000 { break }
        }
        return candidate
    }

    /// The instant the current cycle began (used for the gauge fraction).
    ///
    /// For a recurring schedule this is the latest occurrence at or before `now`
    /// (the anchor alone would be wrong: the cycle moves on while the anchor
    /// stays fixed). For an "on a date" schedule there is no repeating cycle,
    /// so the anchor (creation / last reset) is used as the reference start.
    public static func cycleStart(for countdown: Countdown, now: Date, calendar: Calendar) -> Date {
        switch countdown.schedule.mode {
        case .recurring:
            return previousOccurrence(before: now, of: countdown.schedule, in: calendar)
        case .byDate:
            return countdown.schedule.anchor
        }
    }

    /// Total length of the current cycle in seconds (used for the gauge fraction).
    public static func cycleLength(for countdown: Countdown, now: Date, calendar: Calendar) -> Int {
        let start = cycleStart(for: countdown, now: now, calendar: calendar)
        let end = expirationDate(for: countdown, now: now, calendar: calendar)
        let seconds = end.timeIntervalSince(start)
        return seconds > 0 ? Int(seconds) : 1
    }

    /// Adds a calendar- or elapsed-time based period to a date.
    public static func advance(_ date: Date, by period: Period, calendar: Calendar) -> Date {
        guard period.amount > 0 else { return date }
        let component = component(for: period.unit)
        return calendar.date(byAdding: component, value: period.amount, to: date) ?? date
    }

    public static func component(for unit: TimeUnit) -> Calendar.Component {
        switch unit {
        case .minutes: return .minute
        case .hours: return .hour
        case .days: return .day
        case .weeks: return .weekOfYear
        case .months: return .month
        case .years: return .year
        }
    }

    /// Remaining seconds from a date until an expiration date.
    public static func remaining(until expiration: Date, from now: Date) -> Remaining {
        let seconds = expiration.timeIntervalSince(now)
        let rounded = seconds.rounded(.down)
        return Remaining(totalSeconds: rounded <= 0 ? 0 : Int(rounded))
    }

    /// The set of thresholds actually in force for a countdown. When the user
    /// has not configured any, the reference appearance is matched with
    /// built-in bands (14 days -> yellow, 7 days -> orange).
    public static func effectiveThresholds(for countdown: Countdown) -> [Threshold] {
        if !countdown.thresholds.isEmpty { return countdown.thresholds }
        return [
            Threshold(amount: 14, unit: .days, tone: .yellow),
            Threshold(amount: 7, unit: .days, tone: .orange),
        ]
    }

    public static func thresholdSeconds(for threshold: Threshold) -> Int {
        let per: Int
        switch threshold.unit {
        case .minutes: per = 60
        case .hours: per = 3_600
        case .days: per = 86_400
        case .weeks: per = 604_800
        case .months: per = 2_592_000
        case .years: per = 31_536_000
        }
        return per * threshold.amount
    }

    /// The full rendering model for one countdown at one moment.
    public static func snapshot(for countdown: Countdown, now: Date, calendar: Calendar) -> CycleSnapshot {
        let expiration = expirationDate(for: countdown, now: now, calendar: calendar)

        let rem = remaining(until: expiration, from: now)
        let overdue = Remaining(totalSeconds: max(0, Int((now.timeIntervalSince(expiration)).rounded(.down))))

        let tone: StatusTone
        if rem.isZero {
            tone = .red
        } else {
            let thresholds = effectiveThresholds(for: countdown)
                .filter { thresholdSeconds(for: $0) > 0 }
                .sorted { thresholdSeconds(for: $0) < thresholdSeconds(for: $1) }
            tone = thresholds.first(where: { rem.totalSeconds <= thresholdSeconds(for: $0) })?.tone ?? .green
        }

        let value: Int
        let unit: TimeUnit
        if rem.isZero {
            unit = overdue.primaryUnit
            value = overdue.primaryValue
        } else {
            unit = rem.primaryUnit
            value = rem.primaryValue
        }

        let unitName = value == 1 ? unit.displayName : unit.pluralDisplayName
        // Continue the displayed count through zero. The negative sign makes
        // an overdue cadence immediately distinguishable from one with time
        // remaining, without changing the non-negative Remaining value used
        // by notification and scheduling logic.
        let valueText = rem.isZero && overdue.totalSeconds > 0 ? "-\(value)" : "\(value)"
        let unitText = rem.isZero ? "\(unitName) overdue" : "\(unitName) left"

        let fraction: Double
        let cycle = max(1, expiration.timeIntervalSince(cycleStart(for: countdown, now: now, calendar: calendar)))
        fraction = rem.isZero ? 0 : min(1, Double(rem.totalSeconds) / Double(cycle))

        return CycleSnapshot(
            remaining: rem,
            overdue: overdue,
            expired: rem.isZero,
            fraction: fraction,
            tone: tone,
            toneName: tone.displayName,
            valueText: valueText,
            unitText: unitText
        )
    }
}
