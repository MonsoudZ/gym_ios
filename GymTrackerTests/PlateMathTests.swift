import XCTest
@testable import GymTracker

final class PlateMathTests: XCTestCase {
    private let lb = PlateMath.poundPlates
    private let kg = PlateMath.kilogramPlates

    func testHeaviestPlatesFirst() {
        let loading = PlateMath.loading(total: 225, bar: 45, plates: lb)!
        XCTAssertEqual(loading.perSide, [45, 45])
        XCTAssertEqual(loading.shortBy, 0)
        XCTAssertEqual(PlateMath.describe(loading), "45 + 45")
    }

    func testFewestPlates() {
        // 60 a side: 35 + 25 is two plates where 45 + 10 + 5 is three.
        XCTAssertEqual(PlateMath.loading(total: 165, bar: 45, plates: lb)!.perSide, [35, 25])
        XCTAssertEqual(PlateMath.loading(total: 195, bar: 45, plates: lb)!.perSide, [45, 25, 5])
    }

    func testSmallPlates() {
        XCTAssertEqual(PlateMath.loading(total: 50, bar: 45, plates: lb)!.perSide, [2.5])
        XCTAssertEqual(PlateMath.loading(total: 102.5, bar: 20, plates: kg)!.perSide, [25, 15, 1.25])
        XCTAssertEqual(PlateMath.describe(PlateMath.loading(total: 22.5, bar: 20, plates: kg)!), "1.25")
    }

    func testEmptyBarAndBelowIt() {
        let empty = PlateMath.loading(total: 45, bar: 45, plates: lb)!
        XCTAssertEqual(empty.perSide, [])
        XCTAssertEqual(PlateMath.describe(empty), "Empty bar")
        XCTAssertNil(PlateMath.loading(total: 40, bar: 45, plates: lb))
    }

    func testMissingPlatesFallShortToTheNearestWeight() {
        // No 2.5s: 140 lb needs 47.5 a side, so the nearest is 45 a side, 135 lb, 5 lb short.
        let owned = lb.filter { $0 != 2.5 }
        let loading = PlateMath.loading(total: 140, bar: 45, plates: owned)!
        XCTAssertEqual(loading.perSide, [45])
        XCTAssertEqual(loading.shortBy, 5)
        XCTAssertEqual(loading.total, 135)
    }

    func testOwnedRoundTrips() {
        let missing = PlateMath.missingString([2.5, 35])
        XCTAssertEqual(missing, "2.5,35.0")
        XCTAssertEqual(PlateMath.owned(metric: false, missing: missing), [45, 25, 10, 5])
        XCTAssertEqual(PlateMath.owned(metric: true, missing: PlateMath.missingString([1.25])), [25, 20, 15, 10, 5, 2.5])
        XCTAssertEqual(PlateMath.owned(metric: false, missing: ""), lb)
    }
}
