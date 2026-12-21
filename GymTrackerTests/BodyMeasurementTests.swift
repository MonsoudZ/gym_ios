import XCTest
@testable import GymTracker

final class BodyMeasurementTests: XCTestCase {
    private func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: n * 86_400) }
    private func point(_ n: Double, _ v: Double) -> DatedValue { DatedValue(date: day(n), value: v) }

    func testChangeOverFourWeeksFromTheReadingAtOrBeforeTheCutoff() throws {
        let change = try XCTUnwrap(MeasurementTrend.change([point(35, 82), point(0, 84), point(7, 83.5), point(14, 83)]))
        XCTAssertEqual(change.latest, point(35, 82))
        XCTAssertEqual(change.from, day(7), "the last reading at or before 28 days back")
        XCTAssertEqual(change.change ?? 0, -1.5, accuracy: 1e-9)
    }

    func testNewSitesCompareWithTheirFirstReadingOnceTwoWeeksOld() throws {
        XCTAssertEqual(try XCTUnwrap(MeasurementTrend.change([point(0, 38), point(14, 38.6)])).change ?? 0, 0.6, accuracy: 1e-9)
        let young = try XCTUnwrap(MeasurementTrend.change([point(0, 38), point(10, 38.6)]))
        XCTAssertNil(young.change)
        XCTAssertNil(young.from)
        XCTAssertNil(MeasurementTrend.change([]))
    }

    func testWeightChangeOverTheSameDates() throws {
        let waist = try XCTUnwrap(MeasurementTrend.change([point(0, 84), point(28, 84.3)]))
        let trend = (0...30).map { point(Double($0), 80 + Double($0) * 0.05) }
        XCTAssertEqual(MeasurementTrend.weightChange(over: waist, trend: trend) ?? 0, 1.4, accuracy: 1e-9)
        XCTAssertNil(MeasurementTrend.weightChange(over: waist, trend: [point(20, 80)]), "no trend at the start")
    }

    func testSitesRoundTripThroughTheirRawValue() {
        for site in MeasurementSite.allCases { XCTAssertEqual(MeasurementSite(rawValue: site.rawValue), site) }
    }
}
