import XCTest
import Foundation

/// Helpers shared across the test suite. The persistence layer stores dates as
/// whole-second ISO-8601 strings, so tests build their reference dates the same
/// way to make round-trip comparisons exact.
enum TestDate {
    /// A UTC date with whole-second precision (no sub-second component), matching
    /// the precision the JSON store actually preserves.
    static func utc(_ year: Int, _ month: Int, _ day: Int,
                   _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: components)!
    }

    /// A fixed calendar pinned to UTC so calendar arithmetic in the math tests is
    /// deterministic regardless of the machine's locale or time zone.
    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }
}

/// Tests for the shared model layer: units, periods, thresholds, schedules,
/// categories, reset entries, countdowns, and the store document.
final class ModelTests: XCTestCase {

    // MARK: - TimeUnit

    func testTimeUnitDisplayNames() {
        XCTAssertEqual(TimeUnit.minutes.displayName, "minute")
        XCTAssertEqual(TimeUnit.hours.displayName, "hour")
        XCTAssertEqual(TimeUnit.days.displayName, "day")
        XCTAssertEqual(TimeUnit.weeks.displayName, "week")
        XCTAssertEqual(TimeUnit.months.displayName, "month")
        XCTAssertEqual(TimeUnit.years.displayName, "year")
    }

    func testTimeUnitPluralDisplayNames() {
        XCTAssertEqual(TimeUnit.minutes.pluralDisplayName, "minutes")
        XCTAssertEqual(TimeUnit.hours.pluralDisplayName, "hours")
        XCTAssertEqual(TimeUnit.days.pluralDisplayName, "days")
        XCTAssertEqual(TimeUnit.weeks.pluralDisplayName, "weeks")
        XCTAssertEqual(TimeUnit.months.pluralDisplayName, "months")
        XCTAssertEqual(TimeUnit.years.pluralDisplayName, "years")
    }

    func testTimeUnitElapsedFlag() {
        // Minutes and hours are elapsed-time units; the rest are calendar units.
        XCTAssertTrue(TimeUnit.minutes.isElapsed)
        XCTAssertTrue(TimeUnit.hours.isElapsed)
        XCTAssertFalse(TimeUnit.days.isElapsed)
        XCTAssertFalse(TimeUnit.weeks.isElapsed)
        XCTAssertFalse(TimeUnit.months.isElapsed)
        XCTAssertFalse(TimeUnit.years.isElapsed)
    }

    func testTimeUnitSecondsPerUnit() {
        XCTAssertEqual(TimeUnit.minutes.secondsPerUnit, 60)
        XCTAssertEqual(TimeUnit.hours.secondsPerUnit, 3_600)
        XCTAssertNil(TimeUnit.days.secondsPerUnit)
        XCTAssertNil(TimeUnit.weeks.secondsPerUnit)
        XCTAssertNil(TimeUnit.months.secondsPerUnit)
        XCTAssertNil(TimeUnit.years.secondsPerUnit)
    }

    func testTimeUnitRawValueRoundTrip() {
        for unit in TimeUnit.allCases {
            XCTAssertEqual(TimeUnit(rawValue: unit.rawValue), unit)
        }
        XCTAssertEqual(TimeUnit.allCases.count, 6)
    }

    // MARK: - Period

    func testPeriodInitClampsToAtLeastOne() {
        var period = Period(amount: 0, unit: .days)
        XCTAssertEqual(period.amount, 1)
        period = Period(amount: -3, unit: .hours)
        XCTAssertEqual(period.amount, 1)
        period = Period(amount: 10, unit: .days)
        XCTAssertEqual(period.amount, 10)
    }

    func testPeriodIdentity() {
        let a = Period(amount: 4, unit: .weeks)
        let b = Period(amount: 4, unit: .weeks)
        let c = Period(amount: 4, unit: .days)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
        XCTAssertEqual(a.id, b.id)
        XCTAssertNotEqual(a.id, c.id)
    }

    func testPeriodDisplayNameSingular() {
        XCTAssertEqual(Period(amount: 1, unit: .hours).displayName, "1 hour")
        XCTAssertEqual(Period(amount: 2, unit: .days).displayName, "2 days")
        XCTAssertEqual(Period(amount: 1, unit: .months).displayName, "1 month")
        XCTAssertEqual(Period(amount: 3, unit: .years).displayName, "3 years")
    }

    func testPeriodCodableRoundTrip() throws {
        let period = Period(amount: 7, unit: .months)
        let data = try JSONEncoder.cadence.encode(period)
        let decoded = try JSONDecoder.cadence.decode(Period.self, from: data)
        XCTAssertEqual(period, decoded)
    }

    // MARK: - StatusTone

    func testStatusToneDisplayNames() {
        XCTAssertEqual(StatusTone.green.displayName, "Current")
        XCTAssertEqual(StatusTone.yellow.displayName, "Approaching")
        XCTAssertEqual(StatusTone.orange.displayName, "Imminent")
        XCTAssertEqual(StatusTone.red.displayName, "Expired")
    }

    func testStatusToneRawValueRoundTrip() {
        for tone in StatusTone.allCases {
            XCTAssertEqual(StatusTone(rawValue: tone.rawValue), tone)
        }
        XCTAssertEqual(StatusTone.allCases.count, 4)
    }

    // MARK: - Threshold

    func testThresholdInitClampsAmount() {
        let threshold = Threshold(amount: 0, unit: .days, tone: .orange)
        XCTAssertEqual(threshold.amount, 1)
        let negative = Threshold(amount: -5, unit: .days, tone: .orange)
        XCTAssertEqual(negative.amount, 1)
    }

    func testThresholdIdentity() {
        // Identity is carried by the stored UUID, so two thresholds only compare
        // equal when their ids match.
        let id = UUID()
        let a = Threshold(id: id, amount: 3, unit: .hours, tone: .green)
        let b = Threshold(id: id, amount: 3, unit: .hours, tone: .green)
        let c = Threshold(id: UUID(), amount: 3, unit: .hours, tone: .green)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testThresholdCodableRoundTrip() throws {
        let id = UUID()
        let threshold = Threshold(id: id, amount: 7, unit: .days, tone: .green)
        let data = try JSONEncoder.cadence.encode(threshold)
        let decoded = try JSONDecoder.cadence.decode(Threshold.self, from: data)
        XCTAssertEqual(threshold, decoded)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.amount, 7)
        XCTAssertEqual(decoded.unit, .days)
        XCTAssertEqual(decoded.tone, .green)
    }

    // MARK: - NotifyPrefs

    func testNotifyPrefsDefaults() {
        let prefs = NotifyPrefs()
        XCTAssertTrue(prefs.atThresholds)
        XCTAssertTrue(prefs.atExpiration)
        XCTAssertFalse(prefs.periodicAfterExpiration)
    }

    func testNotifyPrefsCodableRoundTrip() throws {
        var prefs = NotifyPrefs()
        prefs.periodicAfterExpiration = true
        let data = try JSONEncoder.cadence.encode(prefs)
        let decoded = try JSONDecoder.cadence.decode(NotifyPrefs.self, from: data)
        XCTAssertEqual(prefs, decoded)
        XCTAssertTrue(decoded.periodicAfterExpiration)
    }

    // MARK: - Category

    func testCategoryCodableRoundTrip() throws {
        let id = UUID()
        let category = Category(id: id, name: "Work", symbol: "briefcase", color: "#3366FF")
        let data = try JSONEncoder.cadence.encode(category)
        let decoded = try JSONDecoder.cadence.decode(Category.self, from: data)
        XCTAssertEqual(category, decoded)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.name, "Work")
        XCTAssertEqual(decoded.symbol, "briefcase")
        XCTAssertEqual(decoded.color, "#3366FF")
    }

    // MARK: - ResetEntry

    func testResetEntryCodableRoundTrip() throws {
        let id = UUID()
        let entry = ResetEntry(
            id: id,
            performedAt: TestDate.utc(2023, 11, 14, 22, 13, 20),
            resetTo: TestDate.utc(2023, 11, 13, 10, 0, 0),
            previousExpiration: TestDate.utc(2023, 11, 20, 8, 30, 0)
        )
        let data = try JSONEncoder.cadence.encode(entry)
        let decoded = try JSONDecoder.cadence.decode(ResetEntry.self, from: data)
        XCTAssertEqual(entry, decoded)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.performedAt, TestDate.utc(2023, 11, 14, 22, 13, 20))
        XCTAssertEqual(decoded.resetTo, TestDate.utc(2023, 11, 13, 10, 0, 0))
        XCTAssertEqual(decoded.previousExpiration, TestDate.utc(2023, 11, 20, 8, 30, 0))
    }

    func testResetEntryWithNoPreviousExpiration() throws {
        let id = UUID()
        let performed = TestDate.utc(2024, 1, 1, 0, 0, 0)
        let entry = ResetEntry(id: id, performedAt: performed, resetTo: performed, previousExpiration: nil)
        XCTAssertNil(entry.previousExpiration)
        let data = try JSONEncoder.cadence.encode(entry)
        let decoded = try JSONDecoder.cadence.decode(ResetEntry.self, from: data)
        XCTAssertEqual(entry, decoded)
        XCTAssertNil(decoded.previousExpiration)
    }

    // MARK: - Schedule

    func testScheduleDefaults() {
        let schedule = Schedule()
        XCTAssertEqual(schedule.mode, .recurring)
        XCTAssertEqual(schedule.period, Period(amount: 1, unit: .days))
        XCTAssertNil(schedule.byDate)
    }

    func testScheduleStaticConstructors() {
        let recurring = Schedule.recurring
        XCTAssertEqual(recurring.mode, .recurring)
        let byDate = Schedule.byDate
        XCTAssertEqual(byDate.mode, .byDate)
    }

    func testScheduleModeDisplayName() {
        XCTAssertEqual(Schedule.Mode.recurring.displayName, "Recurring")
        XCTAssertEqual(Schedule.Mode.byDate.displayName, "On a date")
    }

    func testScheduleCodableRoundTrip() throws {
        let anchor = TestDate.utc(2024, 6, 1, 12, 0, 0)
        let byDate = TestDate.utc(2025, 1, 18, 9, 30, 0)

        var schedule = Schedule(mode: .byDate, period: Period(amount: 2, unit: .months), anchor: anchor, byDate: byDate)
        let data = try JSONEncoder.cadence.encode(schedule)
        let decoded = try JSONDecoder.cadence.decode(Schedule.self, from: data)
        XCTAssertEqual(schedule, decoded)
        XCTAssertEqual(decoded.mode, .byDate)
        XCTAssertEqual(decoded.byDate, byDate)
        XCTAssertEqual(decoded.anchor, anchor)
        XCTAssertEqual(decoded.period, Period(amount: 2, unit: .months))
    }

    // MARK: - Countdown

    func testCountdownDefaults() {
        let countdown = Countdown(name: "Test", schedule: Schedule())
        XCTAssertEqual(countdown.name, "Test")
        XCTAssertEqual(countdown.note, "")
        XCTAssertEqual(countdown.symbol, "clock.fill")
        XCTAssertNil(countdown.accent)
        XCTAssertNil(countdown.categoryID)
        XCTAssertTrue(countdown.thresholds.isEmpty)
        XCTAssertFalse(countdown.pinned)
        XCTAssertFalse(countdown.archived)
        XCTAssertEqual(countdown.history.count, 0)
    }

    func testCountdownIdentity() {
        let a = Countdown(name: "Same", schedule: Schedule())
        let b = Countdown(name: "Same", schedule: Schedule())
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertNotEqual(a, b)
    }

    func testCountdownCodableRoundTrip() throws {
        let id = UUID()
        let created = TestDate.utc(2024, 1, 1, 0, 0, 0)
        let updated = TestDate.utc(2024, 6, 15, 13, 45, 0)
        var schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .months), anchor: created)
        var countdown = Countdown(
            id: id,
            name: "Pay Bills",
            note: "Every month on the 1st",
            symbol: "dollarsign.circle",
            schedule: schedule,
            createdAt: created,
            updatedAt: updated
        )
        countdown.accent = "#FF0000"

        let data = try JSONEncoder.cadence.encode(countdown)
        let decoded = try JSONDecoder.cadence.decode(Countdown.self, from: data)
        XCTAssertEqual(countdown, decoded)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.name, "Pay Bills")
        XCTAssertEqual(decoded.note, "Every month on the 1st")
        XCTAssertEqual(decoded.symbol, "dollarsign.circle")
        XCTAssertEqual(decoded.accent, "#FF0000")
        XCTAssertEqual(decoded.createdAt, created)
        XCTAssertEqual(decoded.updatedAt, updated)
        XCTAssertEqual(decoded.schedule.mode, .recurring)
    }

    // MARK: - StoreDocument

    func testStoreDocumentDefaults() {
        let document = StoreDocument()
        XCTAssertTrue(document.categories.isEmpty)
        XCTAssertTrue(document.countdowns.isEmpty)
        XCTAssertEqual(document.version, 1)
    }

    func testStoreDocumentCodableRoundTrip() throws {
        let categoryId = UUID()
        let countdownId = UUID()
        let created = TestDate.utc(2024, 2, 1, 8, 0, 0)

        var document = StoreDocument()
        document.categories.append(Category(id: categoryId, name: "Personal", symbol: "person", color: "#FF0000"))
        document.countdowns.append(Countdown(id: countdownId, name: "Vacation", schedule: Schedule(mode: .byDate), createdAt: created, updatedAt: created))

        let data = try JSONEncoder.cadence.encode(document)
        let decoded = try JSONDecoder.cadence.decode(StoreDocument.self, from: data)
        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.categories.count, 1)
        XCTAssertEqual(decoded.categories.first?.name, "Personal")
        XCTAssertEqual(decoded.countdowns.count, 1)
        XCTAssertEqual(decoded.countdowns.first?.name, "Vacation")
        XCTAssertEqual(decoded.countdowns.first?.id, countdownId)
        XCTAssertEqual(decoded.categories.first?.id, categoryId)
    }

    // MARK: - ISO8601 date codec

    func testISO8601FormatString() {
        // A known whole-second UTC date must render as canonical ISO-8601 with a Z.
        let date = TestDate.utc(2024, 3, 15, 14, 30, 0)
        XCTAssertEqual(ISO8601Format.string(from: date), "2024-03-15T14:30:00Z")

        let midnight = TestDate.utc(2023, 12, 31, 23, 59, 59)
        XCTAssertEqual(ISO8601Format.string(from: midnight), "2023-12-31T23:59:59Z")

        let epoch = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(ISO8601Format.string(from: epoch), "1970-01-01T00:00:00Z")
    }

    func testISO8601FormatRoundTrip() {
        // The codec preserves whole-second precision exactly.
        let dates = [
            TestDate.utc(2024, 3, 15, 14, 30, 0),
            TestDate.utc(2023, 12, 31, 23, 59, 59),
            TestDate.utc(2025, 1, 1, 0, 0, 0),
            Date(timeIntervalSince1970: 0),
            Date(timeIntervalSince1970: 1_710_513_000), // 2024-03-15T14:30:00Z
        ]
        for date in dates {
            let text = ISO8601Format.string(from: date)
            let restored = ISO8601Format.date(from: text)
            XCTAssertEqual(restored, date, "failed to round-trip \(text)")
        }
    }

    func testISO8601FormatParsesKnownString() {
        let text = "2024-03-15T14:30:00Z"
        let date = ISO8601Format.date(from: text)
        XCTAssertNotNil(date)
        XCTAssertEqual(date, TestDate.utc(2024, 3, 15, 14, 30, 0))
    }

    func testISO8601FormatInvalidInput() {
        XCTAssertNil(ISO8601Format.date(from: "not a date"))
        XCTAssertNil(ISO8601Format.date(from: ""))
        XCTAssertNil(ISO8601Format.date(from: "2024-13-45T99:99:99Z"))
    }
}
