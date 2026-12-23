import XCTest
@testable import GymTracker

final class NutrientDetailTests: XCTestCase {
    func testScalingKeepsUnknownUnknown() {
        let per100 = NutrientDetail(sugar: 10, sodiumMg: 400)
        let half = per100.scaled(by: 0.5)
        XCTAssertEqual(half.sugar, 5)
        XCTAssertEqual(half.sodiumMg, 200)
        XCTAssertNil(half.saturatedFat)
        XCTAssertNil(half.potassiumMg)
        XCTAssertTrue(NutrientDetail().isEmpty)
        XCTAssertFalse(half.isEmpty)
    }

    func testFillingTakesOnlyWhatIsMissing() {
        let scanned = NutrientDetail(sugar: 2, sodiumMg: nil)
        let saved = NutrientDetail(sugar: 9, sodiumMg: 300)
        let merged = scanned.filling(from: saved)
        XCTAssertEqual(merged.sugar, 2, "a value the new description gives wins")
        XCTAssertEqual(merged.sodiumMg, 300, "one it leaves unknown keeps the old")
    }

    func testDayTotalsCountOnlyFoodsThatGaveTheNutrient() {
        let totals = NutrientDetail.totals([
            NutrientDetail(sugar: 5, sodiumMg: 500),
            NutrientDetail(sodiumMg: 700),
            NutrientDetail(),
        ])
        XCTAssertEqual(totals[.sodium], NutrientDetail.Total(amount: 1200, known: 2, foods: 3))
        XCTAssertEqual(totals[.sugar]?.known, 1)
        XCTAssertFalse(totals[.sodium]!.isComplete)
        XCTAssertNil(totals[.potassium], "a nutrient no food gave is absent, not zero")
        XCTAssertTrue(NutrientDetail.totals([]).isEmpty)
    }

    func testFoodDraftScalesDetailWithItsMacros() {
        let label = FoodDraft.from(name: "Bar", basisGrams: 50, kcal: 200, protein: 20, carbs: 20, fat: 6, fibre: 3,
                                   detail: NutrientDetail(sugar: 4, sodiumMg: 150))
        XCTAssertEqual(label.detailPer100g.sugar ?? 0, 8, accuracy: 1e-9)
        XCTAssertEqual(label.detail(forGrams: 25).sodiumMg ?? 0, 75, accuracy: 1e-9)
        XCTAssertNil(label.detail(forGrams: 25).cholesterolMg)
    }

    func testReferences() {
        XCTAssertEqual(NutrientDetail.reference(for: .sodium, kcalTarget: 2500, isMale: true), .init(amount: 2300, isLimit: true))
        XCTAssertEqual(NutrientDetail.reference(for: .saturatedFat, kcalTarget: 2700, isMale: true)?.amount ?? 0, 30, accuracy: 1e-9)
        XCTAssertEqual(NutrientDetail.reference(for: .potassium, kcalTarget: 2000, isMale: false)?.amount, 2600)
        XCTAssertNil(NutrientDetail.reference(for: .sugar, kcalTarget: 2000, isMale: true))
        XCTAssertNil(NutrientDetail.reference(for: .saturatedFat, kcalTarget: 0, isMale: true))
    }
}
