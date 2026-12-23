import Foundation

/// Unit-free food description shared by search results, saved foods and the log screen.
nonisolated struct FoodDraft: Hashable, Sendable, Identifiable {
    var name: String
    var brand: String = ""
    var barcode: String? = nil
    var kcalPer100g: Double
    var proteinPer100g: Double = 0
    var carbsPer100g: Double = 0
    var fatPer100g: Double = 0
    var fibrePer100g: Double = 0
    var servingGrams: Double? = nil
    var servingDescription: String? = nil
    /// Household measures: grams in a cup (volume units), grams in one piece and its name.
    var gramsPerCup: Double? = nil
    var pieceGrams: Double? = nil
    var pieceName: String? = nil
    /// Sugar, saturated fat, sodium, cholesterol and potassium per 100 g, where known.
    var detailPer100g = NutrientDetail()

    var id: String { barcode ?? "\(brand)|\(name)" }

    var displayName: String { brand.isEmpty ? name : "\(name) · \(brand)" }

    /// A food described the way a label or a recipe gives it: nutrition for `basisGrams` of it
    /// (a serving, or 100 g), scaled to the per-100 g the app stores.
    static func from(name: String, brand: String = "", basisGrams: Double, kcal: Double, protein: Double, carbs: Double, fat: Double, fibre: Double,
                     servingGrams: Double? = nil, servingDescription: String? = nil,
                     gramsPerCup: Double? = nil, pieceGrams: Double? = nil, pieceName: String? = nil,
                     detail: NutrientDetail = NutrientDetail()) -> FoodDraft {
        let scale = basisGrams > 0 ? 100 / basisGrams : 0
        return FoodDraft(name: name, brand: brand, kcalPer100g: kcal * scale, proteinPer100g: protein * scale,
                         carbsPer100g: carbs * scale, fatPer100g: fat * scale, fibrePer100g: fibre * scale,
                         servingGrams: servingGrams, servingDescription: servingDescription,
                         gramsPerCup: gramsPerCup, pieceGrams: pieceGrams, pieceName: pieceName,
                         detailPer100g: detail.scaled(by: scale))
    }

    func macros(forGrams grams: Double) -> Macros {
        let f = grams / 100
        return Macros(kcal: kcalPer100g * f, protein: proteinPer100g * f, fat: fatPer100g * f,
                      carbs: carbsPer100g * f, fibre: fibrePer100g * f)
    }

    /// The detail nutrients in `grams` of it.
    func detail(forGrams grams: Double) -> NutrientDetail { detailPer100g.scaled(by: grams / 100) }
}
