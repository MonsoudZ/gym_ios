import XCTest
@testable import GymTracker

final class BlockReviewTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: n * 86_400) }
    private func point(_ n: Double, _ v: Double) -> DatedValue { DatedValue(date: day(n), value: v) }

    /// Block ends on day 100: it starts on day 16, its first four weeks end on day 44 and its last
    /// four begin after day 72.
    private func block(sessions: [Double] = [20, 50, 90], lifts: [(name: String, e1RM: [DatedValue])] = [],
                       weights: [DatedValue] = [], waist: [DatedValue] = [], target: Int = 3) -> BlockReview? {
        BlockReview.compute(sessionDates: sessions.map(day), weeklyTarget: target, lifts: lifts,
                            weights: weights, waist: waist, asOf: day(100), calendar: utc)
    }

    func testNothingUntilTrainingReachesBackToTheBlocksFirstFourWeeks() {
        XCTAssertNil(block(sessions: [50, 90]))
        XCTAssertNil(block(sessions: []))
        XCTAssertNotNil(block(sessions: [44, 90]))
        XCTAssertNotNil(block(sessions: [2, 90]), "history older than the block counts")
    }

    func testEachLiftComparesItsBestAtBothEnds() throws {
        let review = try XCTUnwrap(block(lifts: [
            (name: "Down", e1RM: [point(25, 100), point(85, 95)]),
            (name: "Level", e1RM: [point(20, 100), point(90, 101)]),
            (name: "Up", e1RM: [point(20, 100), point(30, 102), point(60, 120), point(80, 108), point(95, 107)]),
            (name: "Only late", e1RM: [point(80, 50), point(90, 52)]),
            (name: "Only early", e1RM: [point(20, 50), point(30, 52)]),
        ]))
        XCTAssertEqual(review.lifts.map(\.name), ["Up", "Level", "Down"], "up first, then level, then down; one-ended lifts left out")
        let up = review.lifts[0]
        XCTAssertEqual(up.e1RM.from, point(30, 102), "the best of the first four weeks")
        XCTAssertEqual(up.e1RM.to, point(80, 108), "the best of the last four; the middle is not an end")
        XCTAssertEqual(up.direction, .up)
        XCTAssertEqual(review.lifts[1].direction, .level, "1% is inside the level band")
        XCTAssertEqual(review.lifts[2].direction, .down)
        XCTAssertEqual(review.headline, "Stronger on 1 of 3 lifts")
    }

    func testHeadlines() throws {
        let allUp = try XCTUnwrap(block(lifts: [(name: "A", e1RM: [point(20, 100), point(90, 110)]),
                                                (name: "B", e1RM: [point(20, 50), point(90, 55)])]))
        XCTAssertEqual(allUp.headline, "Stronger on all 2 lifts")
        let level = try XCTUnwrap(block(lifts: [(name: "A", e1RM: [point(20, 100), point(90, 100)])]))
        XCTAssertEqual(level.headline, "Lifts held level")
        let down = try XCTUnwrap(block(lifts: [(name: "A", e1RM: [point(20, 100), point(90, 90)])]))
        XCTAssertEqual(down.headline, "No lift is up on 12 weeks ago")
        XCTAssertEqual(try XCTUnwrap(block()).headline, "No lift was trained at both ends of the 12 weeks")
    }

    func testWorkoutsCountedInsideTheBlockOnly() throws {
        let review = try XCTUnwrap(block(sessions: [10, 17, 30, 60, 99, 101], target: 3))
        XCTAssertEqual(review.sessions, 4)
        XCTAssertEqual(review.averagePerWeek, 4.0 / 12, accuracy: 1e-9)
    }

    func testBodyweightIsTheTrendAtEachEnd() throws {
        let weights = (0...99).map { point(Double($0), 80 + Double($0) * 0.02) }
        let change = try XCTUnwrap(try XCTUnwrap(block(weights: weights)).bodyweight)
        XCTAssertEqual(change.from.date, day(17), "the first weigh-in inside the block")
        XCTAssertEqual(change.to.date, day(99))
        XCTAssertGreaterThan(change.change, 0)
        XCTAssertLessThan(change.change, 99 * 0.02, "the trend lags a steady climb, so it shows less than the scale")

        XCTAssertNil(try XCTUnwrap(block(weights: weights.filter { $0.date > day(50) })).bodyweight, "no weigh-in in the first four weeks")
        XCTAssertNil(try XCTUnwrap(block(weights: weights.filter { $0.date < day(60) })).bodyweight, "none in the last four")
    }

    func testWaistIsTheFirstReadingAgainstTheLast() throws {
        let waist = [point(10, 84), point(20, 83.5), point(40, 83), point(75, 82.8), point(98, 82)]
        let change = try XCTUnwrap(try XCTUnwrap(block(waist: waist)).waist)
        XCTAssertEqual(change.from, point(20, 83.5))
        XCTAssertEqual(change.to, point(98, 82))
        XCTAssertEqual(change.change, -1.5, accuracy: 1e-9)
        XCTAssertNil(try XCTUnwrap(block(waist: [point(10, 84), point(98, 82)])).waist, "the day-10 reading is before the block")
    }
}
