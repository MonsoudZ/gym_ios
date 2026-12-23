import Foundation
import SwiftData

/// One applied weekly check (DESIGN.md §3.3): what the trend and goal were, what changed, and
/// where the running total landed. Kept so the trend of adjustments can be seen, not just summed.
@Model
final class AdjustmentEntry {
    var date: Date
    var kcal: Int
    var trendRatePercentPerWeek: Double
    var goalRatePercentPerWeek: Double
    /// Running total after this adjustment was applied.
    var cumulativeKcalAfter: Double
    var note: String?
    /// The check date this one replaced, so it can be undone. Nil on entries from before undo.
    var previousCheckDate: Date?
    /// The held target this check set, and the one before it (nil: the formula estimate).
    /// Nil on both for checks from before the held target.
    var targetKcalAfter: Double? = nil
    var previousHeldTargetKcal: Double? = nil

    init(date: Date = .now, kcal: Int, trendRatePercentPerWeek: Double, goalRatePercentPerWeek: Double,
         cumulativeKcalAfter: Double, note: String? = nil) {
        self.date = date
        self.kcal = kcal
        self.trendRatePercentPerWeek = trendRatePercentPerWeek
        self.goalRatePercentPerWeek = goalRatePercentPerWeek
        self.cumulativeKcalAfter = cumulativeKcalAfter
        self.note = note
    }
}

extension UserSettings {
    /// Applies a weekly check: holds the target at `fromTargetKcal` plus the change, stamps the
    /// date, and records the entry.
    @discardableResult
    func applyAdjustment(_ adjustment: Adjustment, fromTargetKcal: Double, trendRatePercentPerWeek: Double,
                         in context: ModelContext, on date: Date = .now) -> AdjustmentEntry {
        // No earlier check counts from the day the settings were made (NutritionService).
        let previous = lastAdjustmentDate ?? createdAt
        let previousHeld = heldTargetKcal
        cumulativeAdjustmentKcal += Double(adjustment.kcal)
        heldTargetKcal = fromTargetKcal + Double(adjustment.kcal)
        lastAdjustmentDate = date
        let entry = AdjustmentEntry(date: date, kcal: adjustment.kcal,
                                    trendRatePercentPerWeek: trendRatePercentPerWeek,
                                    goalRatePercentPerWeek: goalRatePercentPerWeek,
                                    cumulativeKcalAfter: cumulativeAdjustmentKcal, note: adjustment.note)
        entry.previousCheckDate = previous
        entry.targetKcalAfter = heldTargetKcal
        entry.previousHeldTargetKcal = previousHeld
        context.insert(entry)
        return entry
    }

    /// Takes back a weekly check applied by mistake: the target and the check date return to
    /// what they were, and the entry goes, so the same check is offered again.
    func undoAdjustment(_ entry: AdjustmentEntry, in context: ModelContext) {
        guard let previous = entry.previousCheckDate else { return }
        cumulativeAdjustmentKcal -= Double(entry.kcal)
        if entry.targetKcalAfter != nil { heldTargetKcal = entry.previousHeldTargetKcal }
        lastAdjustmentDate = previous
        context.delete(entry)
    }
}
