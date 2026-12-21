import XCTest
@testable import GymTracker

final class DatesTests: XCTestCase {
    private let locale = Locale(identifier: "en_US")
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testDayShowsTheYearOnlyOutsideTheCurrentOne() {
        let now = date(2026, 12, 21)
        XCTAssertEqual(Dates.day(date(2026, 12, 14), now: now, calendar: calendar, locale: locale), "Dec 14")
        XCTAssertEqual(Dates.day(date(2025, 12, 14), now: now, calendar: calendar, locale: locale), "Dec 14, 2025")
    }

    func testWeekdayAndRelativeDay() {
        let now = date(2026, 12, 21)
        XCTAssertEqual(Dates.weekday(date(2026, 12, 18), now: now, calendar: calendar, locale: locale), "Friday, Dec 18")
        XCTAssertEqual(Dates.relativeDay(date(2026, 12, 21), now: now, calendar: calendar, locale: locale), "Today")
        XCTAssertEqual(Dates.relativeDay(date(2026, 12, 20), now: now, calendar: calendar, locale: locale), "Yesterday")
        XCTAssertEqual(Dates.relativeDay(date(2026, 12, 18), now: now, calendar: calendar, locale: locale), "Friday, Dec 18")
    }

    func testRangeGivesTheYearOnceWhenBothEndsShareIt() {
        XCTAssertEqual(Dates.range(date(2026, 9, 28), date(2026, 12, 21), calendar: calendar, locale: locale), "Sep 28 – Dec 21, 2026")
        XCTAssertEqual(Dates.range(date(2025, 11, 2), date(2026, 1, 25), calendar: calendar, locale: locale), "Nov 2, 2025 – Jan 25, 2026")
    }
}
