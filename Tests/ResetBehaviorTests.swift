import XCTest
import Foundation

/// Tests for the semantics of the reset feature. The app's reset sets the
/// schedule's anchor (for "recurring" countdowns) or its date (for "on a date"
/// countdowns) and records the previous expiration. These tests drive the
/// resulting schedule through the shared math layer, verifying that "reset to
/// now", "reset to a past date", and "adjust expiration" produce the expected
/// expiration, remaining time, and cycle.
final class ResetBehaviorTests: XCTestCase {

    private var utc: Calendar { TestDate.utcCalendar }

    /// Applies the same schedule mutation the app's reset performs: a recurring
    /// schedule re-anchors; an "on a date" schedule re-sets its date.
    private func reset(_ schedule: Schedule, to date: Date) -> Schedule {
        var s = schedule
        switch s.mode {
        case .recurring: s.anchor = date
        case .byDate: s.byDate = date
        }
        return s
    }

    // MARK: - Reset to now (recurring)

    func testResetToNowRestartsDailyCycleWithFullPeriodRemaining() {
        // Anchoring at "now" means the cycle just restarted: a full 24 hours
        // remain and the gauge reads 100%.
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let schedule = reset(Schedule(mode: .recurring, period: Period(amount: 1, unit: .days)), to: now)
        let c = Countdown(name: "Daily", schedule: schedule)

        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc),
                       TestDate.utc(2024, 1, 11, 12, 0, 0))

        let snap = CountdownMath.snapshot(for: c, now: now, calendar: utc)
        XCTAssertEqual(snap.remaining.totalSeconds, 86_400)
        XCTAssertEqual(snap.fraction, 1.0, accuracy: 1e-9)
        XCTAssertEqual(CountdownMath.cycleStart(for: c, now: now, calendar: utc), now)
    }

    func testResetToNowWeeklyShiftsExpirationBySevenDays() {
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0) // Wednesday
        let schedule = reset(Schedule(mode: .recurring, period: Period(amount: 1, unit: .weeks)), to: now)
        let c = Countdown(name: "Weekly", schedule: schedule)

        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc),
                       TestDate.utc(2024, 1, 17, 12, 0, 0))
        XCTAssertEqual(CountdownMath.remaining(until: TestDate.utc(2024, 1, 17, 12, 0, 0), from: now).totalSeconds,
                       604_800)
    }

    func testResetToNowMonthlyClampsToLastDayOfFebruary() {
        // Jan 31 + 1 month clamps to Feb 29 in a leap year.
        let now = TestDate.utc(2024, 1, 31, 12, 0, 0)
        let schedule = reset(Schedule(mode: .recurring, period: Period(amount: 1, unit: .months)), to: now)
        let c = Countdown(name: "Monthly", schedule: schedule)

        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc),
                       TestDate.utc(2024, 2, 29, 12, 0, 0))
        XCTAssertEqual(CountdownMath.remaining(until: TestDate.utc(2024, 2, 29, 12, 0, 0), from: now).totalSeconds,
                       29 * 86_400)
    }

    func testResetToNowHourlyCycleLengthEqualsOnePeriod() {
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let schedule = reset(Schedule(mode: .recurring, period: Period(amount: 1, unit: .hours)), to: now)
        let c = Countdown(name: "Hourly", schedule: schedule)

        XCTAssertEqual(CountdownMath.cycleLength(for: c, now: now, calendar: utc), 3_600)
        XCTAssertEqual(CountdownMath.remaining(until: TestDate.utc(2024, 1, 10, 13, 0, 0), from: now).totalSeconds,
                       3_600)
    }

    // MARK: - Reset to a past date (recurring)

    func testResetToPastDatePicksFirstOccurrenceStrictlyAfterNow() {
        // Weekly anchor three days ago at 09:00; "now" is later that week, so the
        // next occurrence is the following Wednesday at 09:00.
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        var schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .weeks))
        schedule.anchor = TestDate.utc(2024, 1, 3, 9, 0, 0)
        let c = Countdown(name: "Weekly", schedule: schedule)

        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc),
                       TestDate.utc(2024, 1, 17, 9, 0, 0))
    }

    func testResetToPastDateSkipsAlreadyElapsedOccurrence() {
        // The anchor sits on a past occurrence, and "now" is already past it, so the
        // expiration skips that elapsed period and lands on the next one.
        let now = TestDate.utc(2024, 1, 20, 12, 0, 0)
        var schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .months))
        schedule.anchor = TestDate.utc(2024, 1, 15, 8, 0, 0)
        let c = Countdown(name: "Monthly", schedule: schedule)

        // Occurrences fall on the 15th at 08:00; the Jan 15 one has already elapsed,
        // so the first strictly-after occurrence is Feb 15 at 08:00.
        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc),
                       TestDate.utc(2024, 2, 15, 8, 0, 0))
    }

    // MARK: - Adjust expiration / on-a-date reset

    func testByDateResetToFutureDateSetsExpirationExactly() {
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let target = TestDate.utc(2024, 1, 20, 12, 0, 0) // exactly 10 days after now
        let schedule = reset(Schedule(mode: .byDate, anchor: now, byDate: target), to: target)
        let c = Countdown(name: "Deadline", schedule: schedule)

        XCTAssertEqual(CountdownMath.expirationDate(for: c, now: now, calendar: utc), target)
        XCTAssertEqual(CountdownMath.remaining(until: target, from: now).totalSeconds, 864_000)
    }

    func testByDateResetToPastDateIsAlreadyExpired() {
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let past = TestDate.utc(2024, 1, 5, 9, 0, 0)
        let schedule = reset(Schedule(mode: .byDate, anchor: now, byDate: past), to: past)
        let c = Countdown(name: "Overdue", schedule: schedule)

        let snap = CountdownMath.snapshot(for: c, now: now, calendar: utc)
        XCTAssertTrue(snap.expired)
        XCTAssertEqual(snap.remaining.totalSeconds, 0)
    }

    func testByDateAdjustToNowHasZeroRemaining() {
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let schedule = reset(Schedule(mode: .byDate, anchor: now, byDate: nil), to: now)
        let c = Countdown(name: "Due", schedule: schedule)

        let snap = CountdownMath.snapshot(for: c, now: now, calendar: utc)
        XCTAssertEqual(snap.remaining.totalSeconds, 0)
        XCTAssertTrue(snap.expired)
    }

    func testByDateResetLeavesAnchorAndCycleStartUntouched() {
        // An "on a date" reset changes only the date; the anchor (and therefore the
        // cycle reference start) stays where it was.
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        let anchor = TestDate.utc(2024, 1, 1, 0, 0, 0)
        var schedule = Schedule(mode: .byDate, anchor: anchor, byDate: TestDate.utc(2024, 1, 20, 12, 0, 0))
        schedule = reset(schedule, to: TestDate.utc(2024, 2, 1, 12, 0, 0))
        let c = Countdown(name: "Deadline", schedule: schedule)

        XCTAssertEqual(CountdownMath.cycleStart(for: c, now: now, calendar: utc), anchor)
        XCTAssertEqual(schedule.byDate, TestDate.utc(2024, 2, 1, 12, 0, 0))
        XCTAssertEqual(schedule.anchor, anchor)
    }

    // MARK: - Reset history bookkeeping

    func testResetRecordsPreviousExpirationInHistory() {
        // Before the reset, a daily countdown anchored two days ago at 12:00 expires
        // tomorrow at 12:00; that value is what the reset history should remember.
        let now = TestDate.utc(2024, 1, 10, 12, 0, 0)
        var schedule = Schedule(mode: .recurring, period: Period(amount: 1, unit: .days))
        schedule.anchor = TestDate.utc(2024, 1, 8, 12, 0, 0)
        let before = Countdown(name: "Daily", schedule: schedule)

        let previousExpiration = CountdownMath.expirationDate(for: before, now: now, calendar: utc)
        XCTAssertEqual(previousExpiration, TestDate.utc(2024, 1, 11, 12, 0, 0))

        // After anchoring at now, the previous expiration is no longer the live one.
        schedule.anchor = now
        let after = Countdown(name: "Daily", schedule: schedule)
        let entry = ResetEntry(performedAt: now,
                               resetTo: now,
                               previousExpiration: previousExpiration)
        XCTAssertEqual(entry.previousExpiration, TestDate.utc(2024, 1, 11, 12, 0, 0))
        XCTAssertEqual(entry.resetTo, now)

        let snap = CountdownMath.snapshot(for: after, now: now, calendar: utc)
        XCTAssertEqual(snap.remaining.totalSeconds, 86_400)
    }
}
