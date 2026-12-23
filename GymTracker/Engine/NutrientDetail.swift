import Foundation

/// The nutrients beyond the macros that a label or USDA lists: sugar, saturated fat, sodium,
/// cholesterol and potassium. Each is optional because many sources leave some out, and a
/// missing value must read as "not known", never as zero: a day's sodium summed over foods
/// where half are unknown would look healthier than it is.
nonisolated struct NutrientDetail: Codable, Hashable, Sendable {
    var sugar: Double? = nil          // g
    var saturatedFat: Double? = nil   // g
    var sodiumMg: Double? = nil       // mg
    var cholesterolMg: Double? = nil  // mg
    var potassiumMg: Double? = nil    // mg

    enum Nutrient: String, CaseIterable, Hashable, Sendable {
        case sugar, saturatedFat, sodium, cholesterol, potassium

        var name: String {
            switch self {
            case .sugar: "Sugar"
            case .saturatedFat: "Saturated fat"
            case .sodium: "Sodium"
            case .cholesterol: "Cholesterol"
            case .potassium: "Potassium"
            }
        }

        var unit: String {
            switch self {
            case .sugar, .saturatedFat: "g"
            case .sodium, .cholesterol, .potassium: "mg"
            }
        }
    }

    subscript(_ nutrient: Nutrient) -> Double? {
        get {
            switch nutrient {
            case .sugar: sugar
            case .saturatedFat: saturatedFat
            case .sodium: sodiumMg
            case .cholesterol: cholesterolMg
            case .potassium: potassiumMg
            }
        }
        set {
            switch nutrient {
            case .sugar: sugar = newValue
            case .saturatedFat: saturatedFat = newValue
            case .sodium: sodiumMg = newValue
            case .cholesterol: cholesterolMg = newValue
            case .potassium: potassiumMg = newValue
            }
        }
    }

    var isEmpty: Bool { Nutrient.allCases.allSatisfy { self[$0] == nil } }

    /// Every known value times `factor`; unknown stays unknown.
    func scaled(by factor: Double) -> NutrientDetail {
        var result = NutrientDetail()
        for n in Nutrient.allCases { result[n] = self[n].map { $0 * factor } }
        return result
    }

    /// These values, with any this leaves unknown taken from `other`.
    func filling(from other: NutrientDetail) -> NutrientDetail {
        var result = self
        for n in Nutrient.allCases where result[n] == nil { result[n] = other[n] }
        return result
    }

    /// A day's total of one nutrient: the sum over the foods that gave it, and how many did.
    struct Total: Hashable, Sendable {
        var amount: Double
        var known: Int
        var foods: Int
        /// Every food logged gave this nutrient, so the total is the day's.
        var isComplete: Bool { known == foods }
    }

    /// Per nutrient, the total over `details` (one per food logged). A nutrient no food gave is
    /// left out rather than reported as zero.
    static func totals(_ details: [NutrientDetail]) -> [Nutrient: Total] {
        var result: [Nutrient: Total] = [:]
        for n in Nutrient.allCases {
            let known = details.compactMap { $0[n] }
            guard !known.isEmpty else { continue }
            result[n] = Total(amount: known.reduce(0, +), known: known.count, foods: details.count)
        }
        return result
    }

    /// A reference to read a day's total against, where a public guideline gives one.
    /// Sodium: the US Dietary Guidelines' 2,300 mg a day limit. Saturated fat: under 10% of
    /// calories, here of the day's calorie target. Potassium: the National Academies' adequate
    /// intake, 3,400 mg for men and 2,600 mg for women. Sugar (total, not added) and cholesterol
    /// have no daily number in current guidelines, so none is shown.
    static func reference(for nutrient: Nutrient, kcalTarget: Double, isMale: Bool) -> Reference? {
        switch nutrient {
        case .sodium: Reference(amount: 2300, isLimit: true)
        case .saturatedFat: kcalTarget > 0 ? Reference(amount: kcalTarget * 0.10 / 9, isLimit: true) : nil
        case .potassium: Reference(amount: isMale ? 3400 : 2600, isLimit: false)
        case .sugar, .cholesterol: nil
        }
    }

    struct Reference: Hashable, Sendable {
        var amount: Double
        /// A ceiling to stay under (sodium), not a target to reach (potassium).
        var isLimit: Bool
    }
}
