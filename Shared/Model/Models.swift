import Foundation

// MARK: - Time units

public enum TimeUnit: String, Codable, CaseIterable, Identifiable, Hashable {
    case minutes
    case hours
    case days
    case weeks
    case months
    case years

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .minutes: return "minute"
        case .hours: return "hour"
        case .days: return "day"
        case .weeks: return "week"
        case .months: return "month"
        case .years: return "year"
        }
    }

    public var pluralDisplayName: String {
        switch self {
        case .minutes: return "minutes"
        case .hours: return "hours"
        case .days: return "days"
        case .weeks: return "weeks"
        case .months: return "months"
        case .years: return "years"
        }
    }

    /// True for units measured as a fixed number of seconds (elapsed-time math).
    public var isElapsed: Bool {
        switch self {
        case .minutes, .hours: return true
        case .days, .weeks, .months, .years: return false
        }
    }

    public var secondsPerUnit: Int? {
        switch self {
        case .minutes: return 60
        case .hours: return 3_600
        default: return nil
        }
    }
}

public struct Period: Codable, Hashable, Identifiable {
    public var amount: Int
    public var unit: TimeUnit

    public var id: String { "\(amount)|\(unit.rawValue)" }

    public init(amount: Int, unit: TimeUnit) {
        self.amount = max(1, amount)
        self.unit = unit
    }

    public var displayName: String {
        let unitName = amount == 1 ? unit.displayName : unit.pluralDisplayName
        return "\(amount) \(unitName)"
    }
}

// MARK: - Status

public enum StatusTone: String, Codable, CaseIterable, Hashable, Identifiable {
    case green
    case yellow
    case orange
    case red

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .green: return "Current"
        case .yellow: return "Approaching"
        case .orange: return "Imminent"
        case .red: return "Expired"
        }
    }
}

public struct Threshold: Codable, Hashable, Identifiable {
    public var id: UUID
    public var amount: Int
    public var unit: TimeUnit
    public var tone: StatusTone

    public init(id: UUID = UUID(), amount: Int, unit: TimeUnit, tone: StatusTone) {
        self.id = id
        self.amount = max(1, amount)
        self.unit = unit
        self.tone = tone
    }
}

public struct NotifyPrefs: Codable, Hashable {
    public var atThresholds: Bool
    public var atExpiration: Bool
    public var periodicAfterExpiration: Bool

    public init(atThresholds: Bool = true,
               atExpiration: Bool = true,
               periodicAfterExpiration: Bool = false) {
        self.atThresholds = atThresholds
        self.atExpiration = atExpiration
        self.periodicAfterExpiration = periodicAfterExpiration
    }
}

// MARK: - Categories

public struct Category: Codable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var color: String

    public init(id: UUID = UUID(), name: String, symbol: String, color: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
    }
}

// MARK: - Reset history

public struct ResetEntry: Codable, Hashable, Identifiable {
    public var id: UUID
    /// When the reset action was performed.
    public var performedAt: Date
    /// The completion date the user picked (defaults to "now").
    public var resetTo: Date
    /// The expiration date prior to this reset.
    public var previousExpiration: Date?

    public init(id: UUID = UUID(),
                performedAt: Date,
                resetTo: Date,
                previousExpiration: Date?) {
        self.id = id
        self.performedAt = performedAt
        self.resetTo = resetTo
        self.previousExpiration = previousExpiration
    }
}

// MARK: - Schedule

public struct Schedule: Codable, Hashable {
    public enum Mode: String, Codable, CaseIterable, Identifiable {
        case recurring
        case byDate

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .recurring: return "Recurring"
            case .byDate: return "On a date"
            }
        }
    }

    public var mode: Mode
    public var period: Period
    public var anchor: Date
    public var byDate: Date?

    public init(mode: Mode = .recurring,
                period: Period = Period(amount: 1, unit: .days),
                anchor: Date = Date(),
                byDate: Date? = nil) {
        self.mode = mode
        self.period = period
        self.anchor = anchor
        self.byDate = byDate
    }

    /// Convenience constructors so call sites can write `.recurring` / `.byDate`
    /// directly on a `Schedule` value.
    public static var recurring: Schedule {
        Schedule(mode: .recurring)
    }

    public static var byDate: Schedule {
        Schedule(mode: .byDate)
    }
}

// MARK: - Countdown

public struct Countdown: Codable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var note: String
    public var symbol: String
    public var accent: String?
    public var schedule: Schedule
    public var categoryID: UUID?
    public var thresholds: [Threshold]
    public var notify: NotifyPrefs
    public var pinned: Bool
    public var order: Int
    public var archived: Bool
    /// Optional for backward-compatible decoding of documents written before
    /// pausing was introduced. Nil means not paused.
    public var paused: Bool?
    /// When enabled, a fixed-date cadence advances by its configured period
    /// after it expires. Recurring cadences already do this inherently.
    public var autoReset: Bool?
    public var history: [ResetEntry]
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(),
                name: String,
                note: String = "",
                symbol: String = "clock.fill",
                accent: String? = nil,
                schedule: Schedule = Schedule(),
                categoryID: UUID? = nil,
                thresholds: [Threshold] = [],
                notify: NotifyPrefs = NotifyPrefs(),
                pinned: Bool = false,
                 order: Int = 0,
                 archived: Bool = false,
                 paused: Bool = false,
                 autoReset: Bool = false,
                 history: [ResetEntry] = [],
                createdAt: Date = Date(),
                updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.note = note
        self.symbol = symbol
        self.accent = accent
        self.schedule = schedule
        self.categoryID = categoryID
        self.thresholds = thresholds
        self.notify = notify
        self.pinned = pinned
        self.order = order
        self.archived = archived
        self.paused = paused
        self.autoReset = autoReset
        self.history = history
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isPaused: Bool { paused ?? false }
    public var isAutoResetEnabled: Bool { autoReset ?? false }
}

// MARK: - Store document

public struct StoreDocument: Codable, Hashable {
    public var version: Int
    public var categories: [Category]
    public var countdowns: [Countdown]
    public var updatedAt: Date

    public init(version: Int = 1,
                categories: [Category] = [],
                countdowns: [Countdown] = [],
                updatedAt: Date = Date()) {
        self.version = version
        self.categories = categories
        self.countdowns = countdowns
        self.updatedAt = updatedAt
    }
}
