import Foundation

struct NutritionSnapshot {
    var raw: [DatedValue]
    var trend: [DatedValue]
    var latestWeightKg: Double
    var estimate: ExpenditureEstimate?
    /// Measured expenditure once 14 days are logged, else the formula's estimate.
    var baseKcal: Double
    /// No weekly check has set the target yet: it is the formula estimate plus the goal offset.
    var isProvisional: Bool
    var targetKcal: Double
    /// What the target would be from measured expenditure today (nil until 14 logged days).
    var measuredTargetKcal: Double?
    var macros: Macros
    /// The weight protein is counted against (NutritionEngine.proteinReferenceKg).
    var proteinReferenceKg: Double
    var trendRatePercentPerWeek: Double?
    var suggestedAdjustment: Adjustment?
    var eatenToday: Macros
    /// Days left out of the expenditure estimate: marked not fully logged, or far under the usual.
    var excludedDays: Set<Date>
    var partialDays: Set<Date>

    /// The one sentence shown wherever a provisional target appears, so Today and Nutrition agree.
    static let provisionalNote = "Provisional target from the Mifflin–St Jeor formula. After about two weeks of logged weight and food, the weekly check switches it to your measured expenditure."
}

enum NutritionService {
    /// How far back intake is fetched for the snapshot: the 14-day window plus room for gaps.
    nonisolated static let intakeLookbackDays = 60

    static func snapshot(settings: UserSettings, weights: [BodyweightEntry], intake: [IntakeEntry], asOf: Date = .now) -> NutritionSnapshot {
        let cal = Calendar.current
        let raw = weights.map { DatedValue(date: $0.date, value: $0.kg) }.sorted { $0.date < $1.date }
        let trend = NutritionEngine.trend(raw)
        let latestWeight = trend.last?.value ?? settings.assumedWeightKg

        var byDay: [Date: Double] = [:]
        for entry in intake { byDay[cal.startOfDay(for: entry.date), default: 0] += entry.kcal }
        // Exclude today: it is still being logged.
        let today = cal.startOfDay(for: asOf)
        let loggedDays = byDay.filter { $0.key < today }.map { DatedValue(date: $0.key, value: $0.value) }
        // Partly logged days are left out (DESIGN.md §3.2): far under the usual intake unless the
        // lifter said it counts, or marked not fully logged by the lifter.
        let marked = Set(settings.incompleteIntakeDays.map { cal.startOfDay(for: $0) })
        let counted = Set(settings.countedIntakeDays.map { cal.startOfDay(for: $0) })
        let partial = NutritionEngine.partialDays(loggedDays).subtracting(counted)
        let excluded = marked.union(partial)
        let intakeSeries = loggedDays.filter { !excluded.contains($0.date) }

        let estimate = NutritionEngine.expenditure(intake: intakeSeries, trend: trend, asOf: asOf)
        let offset = NutritionEngine.dailyGoalOffsetKcal(ratePercentPerWeek: settings.goalRatePercentPerWeek, bodyweightKg: latestWeight)
        let formula = NutritionEngine.mifflinStJeor(weightKg: latestWeight, heightCm: settings.heightCm, ageYears: settings.ageYears,
                                                    isMale: settings.isMale, activityFactor: settings.activityFactor)
        // Measured once the window is full (DESIGN.md §3.2: 14 logged days), not merely past the
        // low-confidence line.
        let measured = estimate.flatMap { $0.loggedDays >= NutritionEngine.windowDays ? $0.tdee : nil }
        let measuredTarget = measured.map { ($0 + offset).rounded(.toNearestOrEven) }
        // The weekly check holds the target (DESIGN.md §3.3); before the first one it is the formula's.
        let provisional = settings.heldTargetKcal == nil
        let target = (settings.heldTargetKcal ?? formula + offset).rounded(.toNearestOrEven)
        let reference = NutritionEngine.proteinReferenceKg(bodyweightKg: latestWeight, heightCm: settings.heightCm)
        let macros = NutritionEngine.macros(kcal: target, bodyweightKg: latestWeight, proteinPerKg: settings.proteinPerKg,
                                            fatFloorPerKg: settings.fatFloorPerKg, proteinReferenceKg: reference)

        let rate = NutritionEngine.trendRatePercentPerWeek(trend: trend, asOf: asOf)
        var suggestion: Adjustment?
        // A week since the last check, or since the goal was set, so a check is not offered against
        // a week on another target. And only on a weigh-in logged since then, and a recent one
        // (`rate` is nil when the latest weigh-in is over a week old): without it the measurement
        // is the one already acted on.
        let anchor = settings.lastAdjustmentDate ?? settings.createdAt
        let dueForAdjustment = NutritionEngine.daysBetween(anchor, asOf) >= 7
        let weighedSince = raw.contains { $0.date > anchor }
        if let measuredTarget, rate != nil, dueForAdjustment, weighedSince {
            suggestion = NutritionEngine.weeklyTargetChange(currentTargetKcal: target, measuredTargetKcal: measuredTarget,
                                                            firstMeasured: provisional)
        }

        var eaten = Macros.zero
        for entry in intake where cal.isDate(entry.date, inSameDayAs: asOf) {
            eaten.kcal += entry.kcal; eaten.protein += entry.protein; eaten.carbs += entry.carbs
            eaten.fat += entry.fat; eaten.fibre += entry.fibre
        }

        return NutritionSnapshot(raw: raw, trend: trend, latestWeightKg: latestWeight, estimate: estimate,
                                 baseKcal: measured ?? formula, isProvisional: provisional, targetKcal: target,
                                 measuredTargetKcal: measuredTarget, macros: macros, proteinReferenceKg: reference,
                                 trendRatePercentPerWeek: rate, suggestedAdjustment: suggestion, eatenToday: eaten,
                                 excludedDays: excluded, partialDays: partial)
    }
}
