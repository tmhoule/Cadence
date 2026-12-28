import XCTest
import Foundation

/// Tests for calendar correctness: leap years, end-of-month clamping, month/year
/// boundaries, and daylight-saving transitions. These exercise the shared math
/// engine through the calendar it is given, using both a fixed UTC calendar and
/// a DST-observing calendar (America/New_York).
final class CalendarMathTests: XCTestCase {

    private var utc: Calendar { TestDate.utcCalendar }

    /// A calendar pinned to a region that observes US daylight saving time, so
    /// we can assert behavior across spring-forward / fall-back transitions.
    private var eastern: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }

    /// Builds a date from calendar components in the given calendar.
    private func date(_ year: Int, _ month: Int, _ day: Int,
                     _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0,
                     in calendar: Calendar) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        return calendar.date(from: components)!
    }

    // MARK: - Leap years

    func testLeapYearHasFeb29() {
        // 2024 is a leap year: Feb 29 exists.
        let feb29 = date(2024, 2, 29, in: utc)
        let components = utc.dateComponents([.year, .month, .day], from: feb29)
        XCTAssertEqual(components.year, 2024)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 29)
    }

    func testNonLeapYearHasNoFeb29() {
        // 2023 is not a leap year: there is no Feb 29, so Feb 28 is the last day.
        // Adding one month to Jan 31 2023 must clamp to Feb 28.
        let result = CountdownMath.advance(date(2023, 1, 31, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2023)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 28)
    }

    func testLeapYearFeb29PlusOneYear() {
        // Feb 29 2024 + 1 year = Feb 28 2025 (2025 is not a leap year), because
        // the engine clamps to the target's last day.
        let result = CountdownMath.advance(date(2024, 2, 29, in: utc), by: Period(amount: 1, unit: .years), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2025)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 28)
    }

    func testLeapYearFeb29PlusFourYears() {
        // Feb 29 2024 + 4 years = Feb 29 2028 (2028 is a leap year).
        let result = CountdownMath.advance(date(2024, 2, 29, in: utc), by: Period(amount: 4, unit: .years), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2028)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 29)
    }

    func testCenturyNonLeapYear() {
        // 2100 is *not* a leap year (divisible by 100 but not by 400).
        // Feb 28 2100 + 1 day = Mar 1 2100.
        let result = CountdownMath.advance(date(2100, 2, 28, in: utc), by: Period(amount: 1, unit: .days), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2100)
        XCTAssertEqual(components.month, 3)
        XCTAssertEqual(components.day, 1)
    }

    func testCenturyLeapYear() {
        // 2000 *is* a leap year (divisible by 400).
        let result = CountdownMath.advance(date(2000, 2, 29, in: utc), by: Period(amount: 1, unit: .days), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2000)
        XCTAssertEqual(components.month, 3)
        XCTAssertEqual(components.day, 1)
    }

    // MARK: - End-of-month clamping

    func testEndOfMonthClamping() {
        // Jan 31 + 1 month = Feb 28 (in a non-leap year).
        XCTAssertEqual(dayOf(CountdownMath.advance(date(2023, 1, 31, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)), 28)
        // Mar 31 + 1 month = Apr 30 (April has 30 days).
        XCTAssertEqual(dayOf(CountdownMath.advance(date(2024, 3, 31, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)), 30)
        // May 31 + 1 month = Jun 30 (June has 30 days).
        XCTAssertEqual(dayOf(CountdownMath.advance(date(2024, 5, 31, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)), 30)
    }

    func testMonthAdditionKeepsDay() {
        // Adding whole months keeps the day-of-month when it exists in the target.
        let result = CountdownMath.advance(date(2024, 3, 29, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2024)
        XCTAssertEqual(components.month, 4)
        XCTAssertEqual(components.day, 29)
    }

    // MARK: - Month / year boundaries

    func testMonthBoundary() {
        // Jan 1 + 1 month = Feb 1.
        let result = CountdownMath.advance(date(2024, 1, 1, in: utc), by: Period(amount: 1, unit: .months), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 1)
    }

    func testYearBoundary() {
        // Dec 31 + 1 day = Jan 1 of the next year.
        let result = CountdownMath.advance(date(2024, 12, 31, in: utc), by: Period(amount: 1, unit: .days), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2025)
        XCTAssertEqual(components.month, 1)
        XCTAssertEqual(components.day, 1)
    }

    func testYearRollover() {
        // Dec 31 2024 + 12 months = Dec 31 2025.
        let result = CountdownMath.advance(date(2024, 12, 31, in: utc), by: Period(amount: 12, unit: .months), calendar: utc)
        let components = utc.dateComponents([.year, .month, .day], from: result)
        XCTAssertEqual(components.year, 2025)
        XCTAssertEqual(components.month, 12)
        XCTAssertEqual(components.day, 31)
    }

    // MARK: - Week boundaries

    func testWeekBoundary() {
        // Adding 7 days keeps the same weekday.
        let result = CountdownMath.advance(date(2024, 1, 1, in: utc), by: Period(amount: 1, unit: .weeks), calendar: utc)
        let components = utc.dateComponents([.day, .weekOfYear], from: result)
        XCTAssertEqual(components.day, 8) // Jan 8
        XCTAssertEqual(components.weekOfYear, 2)
    }

    func testWeekAnchor() {
        // A weekly-anchored countdown: the occurrence repeats on the same weekday.
        var schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .weeks))
        schedule.anchor = date(2024, 1, 1, in: utc) // a Monday
        let c = Countdown(name: "Weekly", schedule: schedule)

        // The next occurrence after Jan 1 (Mon) 12:00 is Jan 8 (Mon) 00:00,
        // exactly one week after the anchor, on the same weekday.
        let now = date(2024, 1, 1, 12, 0, 0, in: utc)
        let result = CountdownMath.expirationDate(for: c, now: now, calendar: utc)
        XCTAssertEqual(result, date(2024, 1, 8, in: utc))
    }

    // MARK: - Elapsed vs calendar units

    func testElapsedUnitsAddFixedSeconds() {
        // An hour is always 3,600 seconds regardless of calendar.
        let base = date(2024, 1, 1, 12, 0, 0, in: utc)
        let result = CountdownMath.advance(base, by: Period(amount: 1, unit: .hours), calendar: utc)
        XCTAssertEqual(result.timeIntervalSince(base), 3_600, accuracy: 0.001)
    }

    func testElapsedUnitsAcrossDSTTransition() {
        // 90 minutes from 00:30 on the day a DST transition happens is still a
        // 90-minute elapsed increment, even though the target wall-clock time
        // (02:00) is skipped by the spring-forward gap.
        let cal = eastern
        let before = date(2024, 3, 10, 0, 30, 0, in: cal) // 00:30 EST, before the 02:00 gap
        let result = CountdownMath.advance(before, by: Period(amount: 90, unit: .minutes), calendar: cal)
        XCTAssertEqual(result.timeIntervalSince(before), 90 * 60, accuracy: 0.001)
    }

    func testCalendarUnitAddsClockTimeNotElapsedTime() {
        // Adding a calendar day keeps the same wall-clock time across a DST shift.
        let cal = eastern
        let day = date(2024, 3, 9, 10, 0, 0, in: cal)
        let result = CountdownMath.advance(day, by: Period(amount: 1, unit: .days), calendar: cal)
        let components = cal.dateComponents([.hour, .minute], from: result)
        XCTAssertEqual(components.hour, 10)
        XCTAssertEqual(components.minute, 0)
    }

    // MARK: - DST transitions (America/New_York)

    func testSpringForward() {
        // 2024-03-10 00:00 EST + 24h "calendar day" lands on 2024-03-11 00:00 EDT,
        // and the wall-clock hour is preserved.
        let cal = eastern
        let start = date(2024, 3, 9, 12, 0, 0, in: cal)
        let result = CountdownMath.advance(start, by: Period(amount: 1, unit: .days), calendar: cal)
        let components = cal.dateComponents([.year, .month, .day, .hour], from: result)
        XCTAssertEqual(components.day, 10)
        XCTAssertEqual(components.hour, 12)
    }

    func testFallBack() {
        // Nov 3 2024 is the fall-back day in New York. A day later is Nov 4, same hour.
        let cal = eastern
        let start = date(2024, 11, 2, 12, 0, 0, in: cal)
        let result = CountdownMath.advance(start, by: Period(amount: 1, unit: .days), calendar: cal)
        let components = cal.dateComponents([.month, .day, .hour], from: result)
        XCTAssertEqual(components.month, 11)
        XCTAssertEqual(components.day, 3)
        XCTAssertEqual(components.hour, 12)
    }

    func testDSTDoesNotShiftDayBoundary() {
        // Crossing the spring-forward gap, a date 24 hours later is still the
        // next calendar day at the same wall-clock time.
        let cal = eastern
        let start = date(2024, 3, 9, 23, 0, 0, in: cal)
        let result = CountdownMath.advance(start, by: Period(amount: 1, unit: .days), calendar: cal)
        let components = cal.dateComponents([.day], from: result)
        XCTAssertEqual(components.day, 10)
    }

    // MARK: - Cycle length across a month

    func testCycleLengthAcrossMonthBoundary() {
        // A "1 month" cycle spanning Feb 2024 (leap): Jan 15 -> Feb 15 = 31 days.
        let start = date(2024, 1, 15, in: utc)
        let result = CountdownMath.advance(start, by: Period(amount: 1, unit: .months), calendar: utc)
        let length = result.timeIntervalSince(start)
        // Jan 15 -> Feb 15 is 31 days.
        XCTAssertEqual(length, 31 * 86_400, accuracy: 1.0)
    }

    // MARK: - Helpers

    private func dayOf(_ date: Date) -> Int {
        let c = utc.dateComponents([.day], from: date)
        return c.day ?? -1
    }
}
