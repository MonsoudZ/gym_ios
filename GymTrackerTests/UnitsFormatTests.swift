import XCTest
@testable import GymTracker

final class UnitsFormatTests: XCTestCase {
    private func kg(lb: Double) -> Double { Units.kg(fromLb: lb) }

    func testSetsAtOneWeightShareTheWeightAndShowOneRPE() {
        let sets = [LoggedSet(weight: kg(lb: 45), reps: 10, isWarmup: true)]
            + [7, 7, 6].map { LoggedSet(weight: kg(lb: 195), reps: $0, rpe: 9) }
        XCTAssertEqual(Units.sets(sets, metric: false), "195 lb × 7, 7, 6 · RPE 9")
    }

    func testSetsAtDifferentWeightsAreWrittenInFullWithAnRPERange() {
        let sets = [LoggedSet(weight: 100, reps: 8, rpe: 8), LoggedSet(weight: 102.5, reps: 6, rpe: 9.5)]
        XCTAssertEqual(Units.sets(sets, metric: true), "100 kg × 8, 102.5 kg × 6 · RPE 8–9.5")
    }

    func testSetsWithoutRPEOrWithRPEHiddenEndAtTheReps() {
        let sets = [LoggedSet(weight: 60, reps: 5), LoggedSet(weight: 60, reps: 5, rpe: 8)]
        XCTAssertEqual(Units.sets([LoggedSet(weight: 60, reps: 5)], metric: true), "60 kg × 5")
        XCTAssertEqual(Units.sets(sets, metric: true, rpe: false), "60 kg × 5, 5")
    }

    func testSetsLeaveOutUnloggedAndWarmUpSets() {
        XCTAssertEqual(Units.sets([LoggedSet(weight: 60, reps: 0)], metric: true), "")
        XCTAssertEqual(Units.sets([LoggedSet(weight: 20, reps: 5, isWarmup: true)], metric: true), "")
    }

    func testEstimatesRoundToWholePoundsOrHalfKilograms() {
        XCTAssertEqual(Units.estimate(kg(lb: 373.7), metric: false), "374 lb")
        XCTAssertEqual(Units.estimate(112.3, metric: true), "112.5 kg")
        XCTAssertEqual(Units.estimate(112.2, metric: true), "112 kg")
        XCTAssertEqual(Units.signedEstimate(kg(lb: 25.3), metric: false), "+25 lb")
        XCTAssertEqual(Units.signedEstimate(-0.2, metric: true), "0 kg")
    }

    func testInchesShowOneDecimal() {
        XCTAssertEqual(Units.length(34.61 * Units.cmPerInch, metric: false), "34.6 in")
        XCTAssertEqual(Units.signedLength(-1.18 * Units.cmPerInch, metric: false), "−1.2 in")
    }

    func testCountsTakeThePluralFromOne() {
        XCTAssertEqual(Units.count(1, "week"), "1 week")
        XCTAssertEqual(Units.count(0, "week"), "0 weeks")
        XCTAssertEqual(Units.count(3, "working set"), "3 working sets")
        XCTAssertEqual(Units.count(2, "person", "people"), "2 people")
    }

    func testLiftChangesCanTakeOneDecimalOfPercent() {
        XCTAssertEqual(Units.percent(2.634, maxFraction: 1), "+2.6%")
        XCTAssertEqual(Units.percent(-0.355), "−0.36%")
    }
}
