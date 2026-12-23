import SwiftUI

/// A nutrition-facts list: calories and macros, then whatever detail nutrients are known.
/// Sugar and fibre sit under carbs and saturated fat under fat, the way a label sets them out.
/// A detail nutrient the food doesn't give is left out of the list, not shown as zero;
/// `NutritionFactsRows.unknownNote` names them for a footer.
struct NutritionFactsRows: View {
    var macros: Macros
    var detail: NutrientDetail

    var body: some View {
        row("Calories", macros.kcal, "kcal", bold: true)
        row("Protein", macros.protein, "g", bold: true)
        row("Carbs", macros.carbs, "g", bold: true)
        row("Fibre", macros.fibre, "g", indent: true)
        if let sugar = detail.sugar { row("Sugar", sugar, "g", indent: true) }
        row("Fat", macros.fat, "g", bold: true)
        if let sat = detail.saturatedFat { row("Saturated fat", sat, "g", indent: true) }
        ForEach([NutrientDetail.Nutrient.sodium, .cholesterol, .potassium], id: \.self) { nutrient in
            if let value = detail[nutrient] { row(nutrient.name, value, nutrient.unit) }
        }
    }

    private func row(_ name: String, _ value: Double, _ unit: String, bold: Bool = false, indent: Bool = false) -> some View {
        LabeledContent {
            Text("\(Units.number(value, maxFraction: unit == "g" && value < 10 ? 1 : 0)) \(unit)").monospacedDigit()
        } label: {
            Text(name)
                .fontWeight(bold ? .medium : .regular)
                .foregroundStyle(indent ? .secondary : .primary)
                .padding(.leading, indent ? 16 : 0)
        }
    }

    /// "Not given for this food: sodium, potassium." or nil when everything is known.
    static func unknownNote(_ detail: NutrientDetail, subject: String = "this food") -> String? {
        let unknown = NutrientDetail.Nutrient.allCases.filter { detail[$0] == nil }
        guard !unknown.isEmpty else { return nil }
        if unknown.count == NutrientDetail.Nutrient.allCases.count {
            return "Sugar, sodium and the other detail nutrients aren't known for \(subject)."
        }
        let names = unknown.map { $0.name.lowercased() }
        return "Not known for \(subject): " + ListFormatter.localizedString(byJoining: names) + "."
    }
}

/// A day's full nutrition: macros against their targets, and the detail nutrients summed over
/// the foods that gave them, read against a public guideline where there is one.
struct DayNutritionView: View {
    var dayLabel: String
    var entries: [IntakeEntry]
    var targets: Macros
    var kcalTarget: Double
    var isMale: Bool

    private var eaten: Macros {
        entries.reduce(into: Macros.zero) { sum, e in
            sum.kcal += e.kcal; sum.protein += e.protein; sum.carbs += e.carbs; sum.fat += e.fat; sum.fibre += e.fibre
        }
    }
    private var totals: [NutrientDetail.Nutrient: NutrientDetail.Total] { NutrientDetail.totals(entries.map(\.detail)) }

    var body: some View {
        List {
            Section {
                macroRow("Calories", eaten.kcal, kcalTarget, "kcal")
                macroRow("Protein", eaten.protein, targets.protein, "g")
                macroRow("Carbs", eaten.carbs, targets.carbs, "g")
                macroRow("Fat", eaten.fat, targets.fat, "g")
                macroRow("Fibre", eaten.fibre, targets.fibre, "g")
            } header: {
                Text("Macros")
            }
            Section {
                if totals.isEmpty {
                    Text("None of the foods logged gives sugar, sodium or the other detail nutrients.")
                        .foregroundStyle(.secondary)
                }
                ForEach(NutrientDetail.Nutrient.allCases, id: \.self) { nutrient in
                    if let total = totals[nutrient] { detailRow(nutrient, total) }
                }
            } header: {
                Text("Detail")
            } footer: {
                Text("Summed over the foods that give each one. Bundled foods and most scanned products do; a food you made without them, or a quick calorie entry, doesn't, so a total marked \"from 3 of 5 foods\" is a floor, not the day's whole amount. Sodium limit: US Dietary Guidelines. Saturated fat: under 10% of your calorie target. Potassium: the National Academies' adequate intake.")
            }
            let missing = entries.filter { $0.detail.isEmpty }
            if !missing.isEmpty, !totals.isEmpty {
                Section {
                    ForEach(missing, id: \.persistentModelID) { Text($0.name) }
                } header: {
                    Text("No detail for")
                }
            }
        }
        .navigationTitle(dayLabel)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func macroRow(_ name: String, _ value: Double, _ target: Double, _ unit: String) -> some View {
        LabeledContent(name) {
            Text(target > 0
                 ? "\(Units.number(value, maxFraction: 0)) of \(Units.number(target, maxFraction: 0)) \(unit)"
                 : "\(Units.number(value, maxFraction: 0)) \(unit)")
                .monospacedDigit()
        }
    }

    private func detailRow(_ nutrient: NutrientDetail.Nutrient, _ total: NutrientDetail.Total) -> some View {
        let reference = NutrientDetail.reference(for: nutrient, kcalTarget: kcalTarget, isMale: isMale)
        let over = reference.map { $0.isLimit && total.amount > $0.amount } ?? false
        return VStack(alignment: .leading, spacing: 4) {
            LabeledContent(nutrient.name) {
                Text("\(Units.number(total.amount, maxFraction: nutrient.unit == "g" && total.amount < 10 ? 1 : 0)) \(nutrient.unit)")
                    .monospacedDigit()
                    .foregroundStyle(over ? .orange : .primary)
            }
            if let reference {
                ProgressView(value: min(total.amount / reference.amount, 1))
                    .tint(over ? .orange : (reference.isLimit ? .blue : .green))
                    .accessibilityHidden(true)
            }
            let parts = [
                reference.map { "\($0.isLimit ? "Limit" : "Aim for") \(Units.number($0.amount, maxFraction: 0)) \(nutrient.unit)" },
                total.isComplete ? nil : "from \(total.known) of \(total.foods) foods",
            ].compactMap { $0 }
            if !parts.isEmpty {
                Text(parts.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
