import XCTest
@testable import Wishbone

final class ReminderTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    private let locale = Locale(identifier: "en_US")

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testTriggerFieldsNarrowAsItRepeats() {
        let day = date(2026, 12, 18) // a Friday
        var plan = ReminderPlan(day: day, hour: 20, minute: 0)
        XCTAssertEqual(plan.triggerComponents(calendar: calendar), DateComponents(year: 2026, month: 12, day: 18, hour: 20, minute: 0))
        plan.repeats = .daily
        XCTAssertEqual(plan.triggerComponents(calendar: calendar), DateComponents(hour: 20, minute: 0))
        plan.repeats = .weekly
        XCTAssertEqual(plan.triggerComponents(calendar: calendar), DateComponents(hour: 20, minute: 0, weekday: 6))
        plan.repeats = .monthly
        XCTAssertEqual(plan.triggerComponents(calendar: calendar), DateComponents(day: 18, hour: 20, minute: 0))
    }

    func testOneOffMustBeInTheFuture() {
        let now = date(2026, 12, 15, 13, 30)
        XCTAssertFalse(ReminderPlan(day: now, hour: 9, minute: 0).isValid(now: now, calendar: calendar))
        XCTAssertTrue(ReminderPlan(day: now, hour: 20, minute: 0).isValid(now: now, calendar: calendar))
        XCTAssertTrue(ReminderPlan(day: now, hour: 9, minute: 0, repeats: .daily).isValid(now: now, calendar: calendar))
    }

    func testFriendlySummaries() {
        let now = date(2026, 12, 15, 13, 30) // Tuesday
        func s(_ d: Date, _ h: Int, _ r: ReminderPlan.Repeat = .once) -> String {
            plain(ReminderPlan(day: d, hour: h, minute: 0, repeats: r).summary(now: now, calendar: calendar, locale: locale))
        }
        XCTAssertEqual(s(now, 20), "Today 8:00 PM")
        XCTAssertEqual(s(date(2026, 12, 16), 9), "Tomorrow 9:00 AM")
        XCTAssertEqual(s(date(2026, 12, 18), 15), "Fri 3:00 PM")
        XCTAssertEqual(s(date(2027, 1, 2), 12), "Jan 2 12:00 PM")
        XCTAssertEqual(s(now, 20, .daily), "Every day at 8:00 PM")
        XCTAssertEqual(s(date(2026, 12, 18), 20, .weekly), "Every Friday at 8:00 PM")
        XCTAssertEqual(s(date(2026, 12, 22), 20, .monthly), "Monthly on the 22nd at 8:00 PM")
        XCTAssertEqual(plain(ReminderPlan(day: date(2026, 12, 18), hour: 20, minute: 0).shortSummary(now: now, calendar: calendar, locale: locale)), "Fri 8 PM")
    }

    /// Time formats put a narrow no-break space before AM/PM.
    private func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    func testTargetRoundTripsThroughUserInfo() {
        let target = ReminderTarget(listID: UUID(), itemID: "srv-7")
        XCTAssertEqual(target.identifier, "wb.remind.srv-7")
        XCTAssertEqual(ReminderTarget(userInfo: target.userInfo), target)
        XCTAssertNil(ReminderTarget(userInfo: ["itemID": "x"]))
    }
}
