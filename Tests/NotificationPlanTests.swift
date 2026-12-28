import XCTest
import Foundation

/// Tests for the notification planning engine: threshold, expiration, and
/// periodic-after-expiration notification generation, plus duration formatting.
final class NotificationPlanTests: XCTestCase {

    private var utc: Calendar { TestDate.utcCalendar }

    /// Fixed reference "now" so threshold/expiration math is deterministic.
    private var now: Date { TestDate.utc(2024, 1, 10, 12, 0, 0) }

    private func countdown(byDate: Date, thresholds: [Threshold] = [], notify: NotifyPrefs) -> Countdown {
        var schedule = Schedule(mode: .byDate)
        schedule.anchor = TestDate.utc(2024, 1, 1, 0, 0, 0)
        schedule.byDate = byDate
        return Countdown(name: "Test", schedule: schedule, thresholds: thresholds, notify: notify)
    }

    private func plan(_ c: Countdown, now: Date? = nil) -> [PlannedNotification] {
        NotificationPlan.plan(for: c, now: now ?? self.now, calendar: utc)
    }

    // MARK: - Thresholds

    func testThresholdNotificationScheduledWhenInFuture() {
        // Expiration is 2 days after now; a 1-day threshold fires 1 day from now.
        let c = countdown(byDate: TestDate.utc(2024, 1, 12, 12, 0, 0),
                          thresholds: [Threshold(amount: 1, unit: .days, tone: .orange)],
                          notify: NotifyPrefs(atThresholds: true, atExpiration: false, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.date, TestDate.utc(2024, 1, 11, 12, 0, 0)) // expiration - 1 day
        XCTAssertEqual(items.first?.title, "Test")
        XCTAssertEqual(items.first?.body, "Only 1 day left until Test is due.")
        XCTAssertFalse(items.first?.repeats ?? true)
    }

    func testThresholdNotificationSkippedWhenInPast() {
        // Expiration is 1 day after now; a 2-day threshold would fire 1 day ago.
        let c = countdown(byDate: TestDate.utc(2024, 1, 11, 12, 0, 0),
                          thresholds: [Threshold(amount: 2, unit: .days, tone: .orange)],
                          notify: NotifyPrefs(atThresholds: true, atExpiration: false, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    func testNoThresholdNotificationsWhenDisabled() {
        let c = countdown(byDate: TestDate.utc(2024, 1, 12, 12, 0, 0),
                          thresholds: [Threshold(amount: 1, unit: .days, tone: .orange)],
                          notify: NotifyPrefs(atThresholds: false, atExpiration: false, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    func testMultipleThresholdsAllScheduled() {
        // Expiration 10 days out; 1-day and 7-day thresholds both fire in the future.
        let c = countdown(byDate: TestDate.utc(2024, 1, 20, 12, 0, 0),
                          thresholds: [
                              Threshold(amount: 1, unit: .days, tone: .orange),
                              Threshold(amount: 7, unit: .days, tone: .yellow),
                          ],
                          notify: NotifyPrefs(atThresholds: true, atExpiration: false, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertEqual(items.count, 2)
        let dates = Set(items.map { $0.date })
        XCTAssertEqual(dates, Set([TestDate.utc(2024, 1, 19, 12, 0, 0), TestDate.utc(2024, 1, 13, 12, 0, 0)]))
    }

    // MARK: - Expiration

    func testExpirationNotificationScheduledWhenFuture() {
        let c = countdown(byDate: TestDate.utc(2024, 1, 12, 12, 0, 0),
                          notify: NotifyPrefs(atThresholds: false, atExpiration: true, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.date, TestDate.utc(2024, 1, 12, 12, 0, 0))
        XCTAssertEqual(items.first?.body, "It's time — Test expires today.")
        XCTAssertFalse(items.first?.repeats ?? true)
    }

    func testNoExpirationNotificationWhenAlreadyExpired() {
        // Expiration is in the past.
        let c = countdown(byDate: TestDate.utc(2024, 1, 9, 12, 0, 0),
                          notify: NotifyPrefs(atThresholds: false, atExpiration: true, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    func testNoExpirationNotificationWhenExpirationEqualsNow() {
        // expiration > now is false when they are equal, so no notification.
        let c = countdown(byDate: now,
                          notify: NotifyPrefs(atThresholds: false, atExpiration: true, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    // MARK: - Periodic after expiration

    func testPeriodicScheduledWhenExpiredAndEnabled() {
        let c = countdown(byDate: TestDate.utc(2024, 1, 9, 12, 0, 0), // now - 1 day (expired)
                          notify: NotifyPrefs(atThresholds: false, atExpiration: false, periodicAfterExpiration: true))
        let items = plan(c)
        XCTAssertEqual(items.count, 1)
        let notification = items.first
        XCTAssertTrue(notification?.repeats ?? false)
        // Next 9 o'clock after 2024-01-10 12:00 is 2024-01-11 09:00.
        XCTAssertEqual(notification?.date, TestDate.utc(2024, 1, 11, 9, 0, 0))
        XCTAssertEqual(notification?.body, "Test is past due. Take care of it and reset.")
    }

    func testNoPeriodicWhenNotExpired() {
        let c = countdown(byDate: TestDate.utc(2024, 1, 12, 12, 0, 0), // future
                          notify: NotifyPrefs(atThresholds: false, atExpiration: false, periodicAfterExpiration: true))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    func testNoPeriodicWhenDisabled() {
        let c = countdown(byDate: TestDate.utc(2024, 1, 9, 12, 0, 0), // expired
                          notify: NotifyPrefs(atThresholds: false, atExpiration: false, periodicAfterExpiration: false))
        let items = plan(c)
        XCTAssertTrue(items.isEmpty)
    }

    func testPeriodicUsesNextNineOClockAfterNow() {
        // Now is 08:00 (before 9 o'clock), so the next 9 o'clock is today.
        let earlyMorning = TestDate.utc(2024, 1, 10, 8, 0, 0)
        let c = countdown(byDate: TestDate.utc(2024, 1, 9, 12, 0, 0), // expired
                          notify: NotifyPrefs(atThresholds: false, atExpiration: false, periodicAfterExpiration: true))
        let items = NotificationPlan.plan(for: c, now: earlyMorning, calendar: utc)
        XCTAssertEqual(items.count, 1)
        // Next 9 o'clock after 08:00 is 09:00 the same day.
        XCTAssertEqual(items.first?.date, TestDate.utc(2024, 1, 10, 9, 0, 0))
    }

    // MARK: - secondsText

    func testSecondsTextDays() {
        XCTAssertEqual(NotificationPlan.secondsText(86_400), "1 day")
        XCTAssertEqual(NotificationPlan.secondsText(172_800), "2 days")
        XCTAssertEqual(NotificationPlan.secondsText(86_400 * 30), "30 days")
    }

    func testSecondsTextHours() {
        XCTAssertEqual(NotificationPlan.secondsText(3_600), "1 hour")
        XCTAssertEqual(NotificationPlan.secondsText(7_200), "2 hours")
        XCTAssertEqual(NotificationPlan.secondsText(86_399), "23 hours")
    }

    func testSecondsTextMinutes() {
        XCTAssertEqual(NotificationPlan.secondsText(60), "1 minute")
        XCTAssertEqual(NotificationPlan.secondsText(120), "2 minutes")
        XCTAssertEqual(NotificationPlan.secondsText(3_599), "59 minutes")
        XCTAssertEqual(NotificationPlan.secondsText(0), "0 minutes")
    }
}
