import XCTest
import Foundation

/// Tests for the pure math engine: remaining-time computation, schedule
/// resolution, cycle geometry, thresholds, and the rendering snapshot.
final class CountdownMathTests: XCTestCase {

    private var utc: Calendar { TestDate.utcCalendar }

    /// Convenience: a UTC date from an ISO string, e.g. "2024-03-15T14:30:00Z".
    private func date(_ iso: String) -> Date {
        let parsed = ISO8601Format.date(from: iso)
        XCTAssertNotNil(parsed, "bad test date: \(iso)")
        return parsed!
    }

    /// Builds a countdown with a fully-configured schedule. The schedule must be
    /// complete before it is captured by the countdown (Schedule is a value type).
    private func countdown(mode: Schedule.Mode, anchor: Date, byDate: Date? = nil,
                           period: Period = Period(amount: 1, unit: .days),
                           thresholds: [Threshold] = []) -> Countdown {
        let schedule = Schedule(mode: mode, period: period, anchor: anchor, byDate: byDate)
        var c = Countdown(name: "Test", schedule: schedule)
        c.thresholds = thresholds
        return c
    }

    // MARK: - Remaining

    func testRemainingClampsNegativeToZero() {
        let r = Remaining(totalSeconds: -5)
        XCTAssertEqual(r.totalSeconds, 0)
        XCTAssertTrue(r.isZero)
        XCTAssertTrue(r.isPast)
    }

    func testRemainingZero() {
        let r = Remaining(totalSeconds: 0)
        XCTAssertEqual(r.totalSeconds, 0)
        XCTAssertTrue(r.isZero)
        XCTAssertTrue(r.isPast)
    }

    func testRemainingPrimaryUnitSelection() {
        // More than 1 day -> days; exactly one day becomes 24 hours.
        XCTAssertEqual(Remaining(totalSeconds: 86_400).primaryUnit, .hours)
        XCTAssertEqual(Remaining(totalSeconds: 90_000).primaryUnit, .days)
        // More than 1 hour through one day -> hours.
        XCTAssertEqual(Remaining(totalSeconds: 3_600).primaryUnit, .minutes)
        XCTAssertEqual(Remaining(totalSeconds: 86_399).primaryUnit, .hours)
        // One hour or less -> minutes.
        XCTAssertEqual(Remaining(totalSeconds: 3_599).primaryUnit, .minutes)
        XCTAssertEqual(Remaining(totalSeconds: 60).primaryUnit, .minutes)
        XCTAssertEqual(Remaining(totalSeconds: 0).primaryUnit, .minutes)
    }

    func testRemainingPrimaryValue() {
        XCTAssertEqual(Remaining(totalSeconds: 86_400).primaryValue, 24)  // 24 hours
        XCTAssertEqual(Remaining(totalSeconds: 172_800).primaryValue, 2)  // 2 days
        XCTAssertEqual(Remaining(totalSeconds: 3_600).primaryValue, 60)   // 60 minutes
        XCTAssertEqual(Remaining(totalSeconds: 5_400).primaryValue, 1)    // 1.5 h -> 1
        XCTAssertEqual(Remaining(totalSeconds: 90).primaryValue, 1)       // 1.5 min -> 1
        // 23 h is the largest value that still presents in hours (< 1 day).
        XCTAssertEqual(Remaining(totalSeconds: 3_600 * 23).primaryValue, 23)
    }

    func testRemainingValueForSmallUnits() {
        // 3,660 s = 1 h 1 min.
        let r = Remaining(totalSeconds: 3_660)
        XCTAssertEqual(r.value(for: .days), 0)
        XCTAssertEqual(r.value(for: .hours), 1)
        XCTAssertEqual(r.value(for: .minutes), 61)
        XCTAssertEqual(r.value(for: .weeks), 0)
        XCTAssertEqual(r.value(for: .months), 0)
        XCTAssertEqual(r.value(for: .years), 0)
    }

    func testRemainingValueForLargeUnits() {
        // 604,800 s = exactly 1 week.
        let week = Remaining(totalSeconds: 604_800)
        XCTAssertEqual(week.value(for: .weeks), 1)
        XCTAssertEqual(week.value(for: .days), 7)
        XCTAssertEqual(week.value(for: .months), 0)

        // 2,592,000 s = 30 days = "1 month" in the engine's approximation.
        let month = Remaining(totalSeconds: 2_592_000)
        XCTAssertEqual(month.value(for: .months), 1)
        XCTAssertEqual(month.value(for: .days), 30)
        XCTAssertEqual(month.value(for: .weeks), 4) // 30 d = 4 wk 2 d -> 4

        // 31,536,000 s = 365 days = "1 year".
        let year = Remaining(totalSeconds: 31_536_000)
        XCTAssertEqual(year.value(for: .years), 1)
        XCTAssertEqual(year.value(for: .months), 12)
        XCTAssertEqual(year.value(for: .days), 365)
        XCTAssertEqual(year.value(for: .weeks), 52) // 365 d = 52 wk 1 d -> 52

        let twoYears = Remaining(totalSeconds: 31_536_000 * 2)
        XCTAssertEqual(twoYears.value(for: .years), 2)
    }

    // MARK: - remaining(until:from:)

    func testRemainingUntilFloorsToWholeSeconds() {
        let now = date("2024-01-01T00:00:00Z")
        let expiration = date("2024-01-01T00:01:30Z") // 90 s later
        let r = CountdownMath.remaining(until: expiration, from: now)
        XCTAssertEqual(r.totalSeconds, 90)
        XCTAssertFalse(r.isZero)
    }

    func testRemainingUntilInPastIsZero() {
        let now = date("2024-01-01T12:00:00Z")
        let expiration = date("2024-01-01T11:00:00Z") // already past
        let r = CountdownMath.remaining(until: expiration, from: now)
        XCTAssertEqual(r.totalSeconds, 0)
        XCTAssertTrue(r.isZero)
    }

    func testRemainingUntilExactNowIsZero() {
        let now = date("2024-01-01T00:00:00Z")
        let r = CountdownMath.remaining(until: now, from: now)
        XCTAssertEqual(r.totalSeconds, 0)
    }

    // MARK: - advance / component

    func testComponentMapping() {
        XCTAssertEqual(CountdownMath.component(for: .minutes), .minute)
        XCTAssertEqual(CountdownMath.component(for: .hours), .hour)
        XCTAssertEqual(CountdownMath.component(for: .days), .day)
        XCTAssertEqual(CountdownMath.component(for: .weeks), .weekOfYear)
        XCTAssertEqual(CountdownMath.component(for: .months), .month)
        XCTAssertEqual(CountdownMath.component(for: .years), .year)
    }

    func testAdvanceAddsCalendarUnits() {
        let base = date("2024-01-15T10:30:00Z")
        let result = CountdownMath.advance(base, by: Period(amount: 2, unit: .days), calendar: utc)
        XCTAssertEqual(result, date("2024-01-17T10:30:00Z"))
    }

    func testAdvanceAcrossMonthBoundary() {
        let base = date("2024-01-31T00:00:00Z")
        // Foundation clamps to the last day of the target month.
        let result = CountdownMath.advance(base, by: Period(amount: 1, unit: .months), calendar: utc)
        XCTAssertEqual(result, date("2024-02-29T00:00:00Z")) // 2024 is a leap year
    }

    func testAdvanceNonLeapYearMonthBoundary() {
        let base = date("2023-01-31T00:00:00Z")
        let result = CountdownMath.advance(base, by: Period(amount: 1, unit: .months), calendar: utc)
        XCTAssertEqual(result, date("2023-02-28T00:00:00Z")) // 2023 is not a leap year
    }

    func testAdvanceByFullDayKeepsTimeOfDay() {
        let base = date("2024-05-15T22:30:00Z")
        let result = CountdownMath.advance(base, by: Period(amount: 3, unit: .days), calendar: utc)
        XCTAssertEqual(result, date("2024-05-18T22:30:00Z"))
    }

    // MARK: - expirationDate (recurring)

    func testExpirationDateRecurringPicksNextOccurrenceAfterNow() {
        // Anchor at midnight Jan 1, daily period. At noon Jan 1 the next
        // occurrence is midnight Jan 2.
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))

        let now = date("2024-01-01T12:00:00Z")
        let expiration = CountdownMath.expirationDate(for: c, now: now, calendar: utc)
        XCTAssertEqual(expiration, date("2024-01-02T00:00:00Z"))
    }

    func testExpirationDateRecurringWhenNowIsBeforeAnchor() {
        // A one-cycle cadence expires one full period after its anchor.
        let c = countdown(mode: .recurring, anchor: date("2024-06-01T00:00:00Z"))

        let now = date("2024-05-01T00:00:00Z")
        let expiration = CountdownMath.expirationDate(for: c, now: now, calendar: utc)
        XCTAssertEqual(expiration, date("2024-06-02T00:00:00Z"))
    }

    func testExpirationDateRecurringSkipsPastOccurrences() {
        // With Auto-reset off, a cadence keeps its original expiry so it can
        // become overdue rather than silently starting another cycle.
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))

        let now = date("2024-01-10T23:00:00Z")
        let expiration = CountdownMath.expirationDate(for: c, now: now, calendar: utc)
        XCTAssertEqual(expiration, date("2024-01-02T00:00:00Z"))
    }

    func testExpirationDateAutoResetRecurringPicksNextOccurrence() {
        var c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))
        c.autoReset = true

        let expiration = CountdownMath.expirationDate(for: c, now: date("2024-01-10T23:00:00Z"), calendar: utc)
        XCTAssertEqual(expiration, date("2024-01-11T00:00:00Z"))
    }

    func testExpirationDateByDateUsesByDate() {
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-12-25T00:00:00Z"))

        let now = date("2024-01-01T00:00:00Z")
        let expiration = CountdownMath.expirationDate(for: c, now: now, calendar: utc)
        XCTAssertEqual(expiration, date("2024-12-25T00:00:00Z"))
    }

    func testExpirationDateByDateFallsBackToAnchorWhenByDateMissing() {
        let c = countdown(mode: .byDate, anchor: date("2024-07-04T00:00:00Z"), byDate: nil)

        let expiration = CountdownMath.expirationDate(for: c, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(expiration, date("2024-07-04T00:00:00Z"))
    }

    // MARK: - nextOccurrence / previousOccurrence

    func testNextOccurrenceStrictlyAfterDate() {
        let schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .days), anchor: date("2024-01-01T00:00:00Z"))

        // The occurrence exactly at "now" is not "after" it; the next one is.
        let result = CountdownMath.nextOccurrence(after: date("2024-01-01T00:00:00Z"), of: schedule, in: utc)
        XCTAssertEqual(result, date("2024-01-02T00:00:00Z"))
    }

    func testNextOccurrenceFromAnchorWhenAnchorInFuture() {
        let schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .days), anchor: date("2024-06-01T00:00:00Z"))

        let result = CountdownMath.nextOccurrence(after: date("2024-01-01T00:00:00Z"), of: schedule, in: utc)
        XCTAssertEqual(result, date("2024-06-01T00:00:00Z"))
    }

    func testPreviousOccurrenceLatestAtOrBeforeDate() {
        let schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .days), anchor: date("2024-01-01T00:00:00Z"))

        // At Jan 10 12:00 the latest daily occurrence at-or-before is Jan 10 00:00.
        let result = CountdownMath.previousOccurrence(before: date("2024-01-10T12:00:00Z"), of: schedule, in: utc)
        XCTAssertEqual(result, date("2024-01-10T00:00:00Z"))
    }

    func testPreviousOccurrenceReturnsAnchorWhenNowBeforeAnchor() {
        let schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .days), anchor: date("2024-06-01T00:00:00Z"))

        // "now" is before the anchor, so the schedule hasn't started; the anchor
        // is returned as the reference point.
        let result = CountdownMath.previousOccurrence(before: date("2024-01-01T00:00:00Z"), of: schedule, in: utc)
        XCTAssertEqual(result, date("2024-06-01T00:00:00Z"))
    }

    // MARK: - cycleStart / cycleLength

    func testCycleStartForRecurringIsPreviousOccurrence() {
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))

        // At Jan 10 12:00, the current daily cycle started at Jan 10 00:00.
        let start = CountdownMath.cycleStart(for: c, now: date("2024-01-10T12:00:00Z"), calendar: utc)
        XCTAssertEqual(start, date("2024-01-10T00:00:00Z"))
    }

    func testCycleStartForByDateIsAnchor() {
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-12-25T00:00:00Z"))

        let start = CountdownMath.cycleStart(for: c, now: date("2024-06-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(start, date("2024-01-01T00:00:00Z"))
    }

    func testCycleLengthForDailySchedule() {
        var c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))
        c.autoReset = true

        // Cycle from Jan 10 00:00 to Jan 11 00:00 = 86,400 s.
        let length = CountdownMath.cycleLength(for: c, now: date("2024-01-10T12:00:00Z"), calendar: utc)
        XCTAssertEqual(length, 86_400)
    }

    func testCycleLengthForHourlySchedule() {
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"), period: Period(amount: 3, unit: .hours))

        // At 00:30 the current 3-hour cycle (00:00-03:00) is in progress; the
        // cycle length is 3 h = 10,800 s.
        let length = CountdownMath.cycleLength(for: c, now: date("2024-01-01T00:30:00Z"), calendar: utc)
        XCTAssertEqual(length, 10_800)
    }

    // MARK: - effectiveThresholds / thresholdSeconds

    func testEffectiveThresholdsReturnsConfiguredWhenSet() {
        let thresholds = [
            Threshold(amount: 3, unit: .days, tone: .green),
            Threshold(amount: 7, unit: .days, tone: .orange),
        ]
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"), thresholds: thresholds)
        let effective = CountdownMath.effectiveThresholds(for: c)
        XCTAssertEqual(effective.count, 2)
        XCTAssertEqual(effective.map { $0.amount }, [3, 7])
    }

    func testEffectiveThresholdsProvidesDefaultsWhenEmpty() {
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"), thresholds: [])
        let effective = CountdownMath.effectiveThresholds(for: c)
        XCTAssertEqual(effective.count, 2)
        // Default bands: 14 days -> yellow, 7 days -> orange.
        let days = effective.compactMap { $0.unit == .days ? $0.amount : nil }.sorted()
        XCTAssertEqual(days, [7, 14])
        let tones = Set(effective.map { $0.tone })
        XCTAssertEqual(tones, Set([.yellow, .orange]))
    }

    func testThresholdSecondsConversion() {
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 1, unit: .minutes, tone: .green)), 60)
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 2, unit: .hours, tone: .green)), 7_200)
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 1, unit: .days, tone: .green)), 86_400)
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 1, unit: .weeks, tone: .green)), 604_800)
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 1, unit: .months, tone: .green)), 2_592_000)
        XCTAssertEqual(CountdownMath.thresholdSeconds(for: Threshold(amount: 1, unit: .years, tone: .green)), 31_536_000)
    }

    // MARK: - snapshot

    func testSnapshotReportsExpiredWhenNowPassesExpiration() {
        // A byDate schedule whose date is in the past.
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-06-01T00:00:00Z"))

        let snap = CountdownMath.snapshot(for: c, now: date("2024-07-01T00:00:00Z"), calendar: utc)
        XCTAssertTrue(snap.expired)
        XCTAssertTrue(snap.remaining.isZero)
        XCTAssertEqual(snap.tone, .red)
        XCTAssertEqual(snap.toneName, "Expired")
    }

    func testSnapshotToneBandsWithDefaultThresholds() {
        // Default thresholds: 14 d -> yellow, 7 d -> orange.
        // 20 days out -> beyond all thresholds -> green.
        let far = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-21T00:00:00Z"))
        var snap = CountdownMath.snapshot(for: far, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.tone, .green)
        XCTAssertEqual(snap.toneName, "Current")

        // 10 days out -> within the 14-day band but not the 7-day band -> yellow.
        let mid = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-11T00:00:00Z"))
        snap = CountdownMath.snapshot(for: mid, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.tone, .yellow)
        XCTAssertEqual(snap.toneName, "Approaching")

        // 5 days out -> within the 7-day band -> orange.
        let near = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-06T00:00:00Z"))
        snap = CountdownMath.snapshot(for: near, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.tone, .orange)
        XCTAssertEqual(snap.toneName, "Imminent")
    }

    func testSnapshotToneUsesCustomThresholds() {
        // Custom thresholds: 48 h -> green, 12 h -> orange.
        let thresholds = [
            Threshold(amount: 48, unit: .hours, tone: .green),
            Threshold(amount: 12, unit: .hours, tone: .orange),
        ]

        // 30 h out -> within the 48 h band (green), not the 12 h band.
        let far = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-02T06:00:00Z"), thresholds: thresholds)
        let snapFar = CountdownMath.snapshot(for: far, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snapFar.tone, .green)

        // 6 h out -> within the 12 h band -> orange.
        let near = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-01T06:00:00Z"), thresholds: thresholds)
        let snapNear = CountdownMath.snapshot(for: near, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snapNear.tone, .orange)
    }

    func testSnapshotToneIsGreenBeyondAllThresholds() {
        // A 1-hour threshold; 100 days out is far beyond it -> green.
        let thresholds = [Threshold(amount: 1, unit: .hours, tone: .orange)]
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-04-10T00:00:00Z"), thresholds: thresholds)
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.tone, .green)
    }

    func testSnapshotValueAndUnitText() {
        // 24 h remain -> "24 hours left".
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-02T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.valueText, "24")
        XCTAssertEqual(snap.unitText, "hours left")
        XCTAssertFalse(snap.remaining.isZero)

        // 1 day past expiration -> "-24 hours overdue".
        let past = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-02T00:00:00Z"))
        let snapPast = CountdownMath.snapshot(for: past, now: date("2024-01-03T00:00:00Z"), calendar: utc)
        XCTAssertTrue(snapPast.expired)
        XCTAssertEqual(snapPast.valueText, "-24")
        XCTAssertEqual(snapPast.unitText, "hours overdue")
    }

    func testSnapshotValueTextPluralizes() {
        // 2 days remain -> "2 days left".
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-03T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.valueText, "2")
        XCTAssertEqual(snap.unitText, "days left")
    }

    func testSnapshotFractionWithinCycle() {
        // Daily cycle from midnight to midnight. At 06:00, 18 of 24 h remain.
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T06:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.fraction, 0.75, accuracy: 0.0001)
    }

    func testSnapshotFractionIsZeroWhenExpired() {
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-06-01T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-07-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.fraction, 0)
    }

    func testSnapshotOverdueCountsPastExpiration() {
        // Expires at the anchor; 90 minutes later.
        let c = countdown(mode: .byDate, anchor: date("2024-01-01T00:00:00Z"), byDate: date("2024-01-01T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T01:30:00Z"), calendar: utc)
        XCTAssertTrue(snap.expired)
        XCTAssertEqual(snap.overdue.totalSeconds, 90 * 60)
    }

    func testSnapshotFractionNeverExceedsOne() {
        // At the very start of the cycle, the full period remains.
        let c = countdown(mode: .recurring, anchor: date("2024-01-01T00:00:00Z"))
        let snap = CountdownMath.snapshot(for: c, now: date("2024-01-01T00:00:00Z"), calendar: utc)
        XCTAssertEqual(snap.fraction, 1, accuracy: 0.0001)
    }
}
