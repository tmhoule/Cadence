import XCTest
import Foundation

/// Smoke test that verifies the test bundle can see the shared layer.
/// The test target compiles the `Shared` sources directly, so the shared
/// types are visible without any import beyond XCTest/Foundation.
final class SetupProbeTests: XCTestCase {

    func testSharedLayerIsVisible() {
        // TimeUnit and Period come from the Shared layer.
        let period = Period(amount: 2, unit: .days)
        XCTAssertEqual(period.amount, 2)
        XCTAssertEqual(period.unit, .days)
        XCTAssertEqual(period.displayName, "2 days")
    }

    func testMathEngineIsVisible() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: 0, minute: 0, second: 0))!
        let expiration = now.addingTimeInterval(3600)
        let remaining = CountdownMath.remaining(until: expiration, from: now)
        XCTAssertEqual(remaining.totalSeconds, 3600)
        XCTAssertFalse(remaining.isZero)
    }
}
