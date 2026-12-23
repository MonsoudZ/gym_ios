import XCTest
@testable import GymTracker

final class CardioTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let now = Date(timeIntervalSince1970: 1_766_000_000)   // a fixed afternoon

    private func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now)! }

    func testTheWeekCountsTodayAndTheSixDaysBefore() {
        let sessions = [
            CardioSession(date: daysAgo(0), kind: .run, minutes: 30, distanceKm: 5, effort: .moderate),
            CardioSession(date: daysAgo(3), kind: .hiit, minutes: 20, distanceKm: nil, effort: .hard),
            CardioSession(date: daysAgo(6), kind: .walk, minutes: 45, distanceKm: 4, effort: .easy),
            CardioSession(date: daysAgo(7), kind: .cycle, minutes: 60, distanceKm: 25, effort: .moderate),
        ]
        let week = CardioRule.week(sessions, now: now, calendar: calendar)
        XCTAssertEqual(week.sessions, 3, "a week ago today falls out")
        XCTAssertEqual(week.minutes, 95)
        XCTAssertEqual(week.hardMinutes, 20)
        XCTAssertEqual(week.guidelineMinutes, 30 + 40 + 45, "a hard minute counts twice")
        XCTAssertEqual(week.distanceKm, 9)
    }

    func testPaceAndSpeedInEitherUnit() {
        XCTAssertEqual(CardioRule.pace(minutes: 30, distanceKm: 5, metric: true) ?? 0, 6, accuracy: 1e-9)
        XCTAssertEqual(CardioRule.pace(minutes: 30, distanceKm: 5, metric: false) ?? 0, 9.656, accuracy: 0.001)
        XCTAssertNil(CardioRule.pace(minutes: 30, distanceKm: nil, metric: true))
        XCTAssertNil(CardioRule.pace(minutes: 30, distanceKm: 0, metric: true))
        XCTAssertEqual(CardioRule.speed(minutes: 60, distanceKm: 30, metric: true) ?? 0, 30, accuracy: 1e-9)
        XCTAssertEqual(CardioRule.speed(minutes: 60, distanceKm: 30, metric: false) ?? 0, 18.64, accuracy: 0.01)
    }

    func testClockAndSummaryLines() {
        XCTAssertEqual(CardioRule.clock(minutes: 5.5), "5:30")
        XCTAssertEqual(CardioRule.clock(minutes: 6.15), "6:09")
        XCTAssertEqual(CardioRule.clock(minutes: 75), "1:15:00")
        let run = CardioSession(date: now, kind: .run, minutes: 32, distanceKm: 5.2, effort: .moderate)
        XCTAssertEqual(CardioRule.summary(run, metric: true), "32 min · 5.2 km · 6:09 /km")
        let ride = CardioSession(date: now, kind: .cycle, minutes: 60, distanceKm: 30, effort: .moderate)
        XCTAssertEqual(CardioRule.summary(ride, metric: true), "60 min · 30 km · 30 km/h")
        let stairs = CardioSession(date: now, kind: .stairs, minutes: 15, distanceKm: nil, effort: .hard)
        XCTAssertEqual(CardioRule.summary(stairs, metric: false), "15 min")
    }

    func testKindsAskForWhatFitsThem() {
        XCTAssertTrue(CardioKind.run.hasDistance)
        XCTAssertFalse(CardioKind.hiit.hasDistance)
        XCTAssertEqual(CardioKind.walk.usualEffort, .easy)
        XCTAssertEqual(CardioKind.hiit.usualEffort, .hard)
        XCTAssertEqual(Set(CardioKind.allCases.map(\.systemImage)).count, CardioKind.allCases.count)
    }
}
