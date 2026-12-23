import XCTest
@testable import Stardive

final class SpendingTests: XCTestCase {
    func testDaysAndMonthsStartAtZero() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "spending-tests"))
        defaults.removePersistentDomain(forName: "spending-tests")
        let spending = Spending(defaults)
        let day = Date(timeIntervalSince1970: 1_800_000_000), week = day.addingTimeInterval(-7 * 86_400), later = day.addingTimeInterval(40 * 86_400)
        spending.add(0.5, on: week)
        spending.add(0.25, on: day)
        spending.add(0.25, on: day)
        XCTAssertEqual(spending.total(.day, on: day), 0.5)
        XCTAssertEqual(spending.total(.month, on: day), 1)
        XCTAssertEqual(spending.total(.month, on: later), 0)
        XCTAssertEqual([0, 0.004, 1.239].map(Spending.text), ["$0.00", "under $0.01", "$1.24"])
    }
}
