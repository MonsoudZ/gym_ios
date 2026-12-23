import Foundation
import SwiftData

/// A food you have logged before, kept so it can be re-logged in two taps.
/// Nutrients are per 100 g, which is how Open Food Facts reports them.
@Model
final class FoodItem {
    var name: String
    var brand: String
    var barcode: String?
    var kcalPer100g: Double
    var proteinPer100g: Double
    var carbsPer100g: Double
    var fatPer100g: Double
    var fibrePer100g: Double
    var servingGrams: Double?
    var servingDescription: String?
    /// Household measures (Portion): what a cup of it weighs, and what one piece weighs and is called.
    var gramsPerCup: Double?
    var pieceGrams: Double?
    var pieceName: String?
    /// Detail nutrients per 100 g (NutrientDetail). Nil is "not known", never zero.
    var sugarPer100g: Double? = nil
    var saturatedFatPer100g: Double? = nil
    var sodiumMgPer100g: Double? = nil
    var cholesterolMgPer100g: Double? = nil
    var potassiumMgPer100g: Double? = nil
    var lastUsed: Date
    var useCount: Int

    init(draft: FoodDraft) {
        name = draft.name
        brand = draft.brand
        barcode = draft.barcode
        kcalPer100g = draft.kcalPer100g
        proteinPer100g = draft.proteinPer100g
        carbsPer100g = draft.carbsPer100g
        fatPer100g = draft.fatPer100g
        fibrePer100g = draft.fibrePer100g
        servingGrams = draft.servingGrams
        servingDescription = draft.servingDescription
        gramsPerCup = draft.gramsPerCup
        pieceGrams = draft.pieceGrams
        pieceName = draft.pieceName
        lastUsed = .now
        useCount = 0
        // Through the computed property, so only once every stored property has a value.
        detailPer100g = draft.detailPer100g
    }

    var draft: FoodDraft {
        FoodDraft(name: name, brand: brand, barcode: barcode, kcalPer100g: kcalPer100g, proteinPer100g: proteinPer100g,
                  carbsPer100g: carbsPer100g, fatPer100g: fatPer100g, fibrePer100g: fibrePer100g,
                  servingGrams: servingGrams, servingDescription: servingDescription,
                  gramsPerCup: gramsPerCup, pieceGrams: pieceGrams, pieceName: pieceName,
                  detailPer100g: detailPer100g)
    }

    var detailPer100g: NutrientDetail {
        get {
            NutrientDetail(sugar: sugarPer100g, saturatedFat: saturatedFatPer100g, sodiumMg: sodiumMgPer100g,
                           cholesterolMg: cholesterolMgPer100g, potassiumMg: potassiumMgPer100g)
        }
        set {
            sugarPer100g = newValue.sugar
            saturatedFatPer100g = newValue.saturatedFat
            sodiumMgPer100g = newValue.sodiumMg
            cholesterolMgPer100g = newValue.cholesterolMg
            potassiumMgPer100g = newValue.potassiumMg
        }
    }

    func update(from draft: FoodDraft) {
        name = draft.name
        brand = draft.brand
        barcode = draft.barcode ?? barcode
        kcalPer100g = draft.kcalPer100g
        proteinPer100g = draft.proteinPer100g
        carbsPer100g = draft.carbsPer100g
        fatPer100g = draft.fatPer100g
        fibrePer100g = draft.fibrePer100g
        servingGrams = draft.servingGrams ?? servingGrams
        servingDescription = draft.servingDescription ?? servingDescription
        gramsPerCup = draft.gramsPerCup ?? gramsPerCup
        pieceGrams = draft.pieceGrams ?? pieceGrams
        pieceName = draft.pieceName ?? pieceName
        // A value the new description gives replaces the old; one it leaves unknown keeps the old.
        detailPer100g = draft.detailPer100g.filling(from: detailPer100g)
    }
}
