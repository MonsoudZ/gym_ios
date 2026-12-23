import Foundation
import SwiftData

@Model
final class BodyweightEntry {
    @Attribute(.unique) var date: Date   // start of day
    var kg: Double
    /// Filled in from Health rather than typed. Only these are updated when Health's number
    /// for the day changes; a typed weight is never overwritten (BodyweightImport).
    var fromHealth: Bool = false

    init(date: Date, kg: Double, fromHealth: Bool = false) {
        self.date = Calendar.current.startOfDay(for: date)
        self.kg = kg
        self.fromHealth = fromHealth
    }
}

@Model
final class IntakeEntry {
    var date: Date
    var name: String
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var fibre: Double
    var grams: Double?
    /// How the amount was given ("½ cup", "2 large eggs"), beside the grams it came to.
    var portionLabel: String?
    /// Detail nutrients for the amount eaten (NutrientDetail). Nil: the food did not say.
    var sugar: Double? = nil
    var saturatedFat: Double? = nil
    var sodiumMg: Double? = nil
    var cholesterolMg: Double? = nil
    var potassiumMg: Double? = nil

    var detail: NutrientDetail {
        get { NutrientDetail(sugar: sugar, saturatedFat: saturatedFat, sodiumMg: sodiumMg, cholesterolMg: cholesterolMg, potassiumMg: potassiumMg) }
        set {
            sugar = newValue.sugar
            saturatedFat = newValue.saturatedFat
            sodiumMg = newValue.sodiumMg
            cholesterolMg = newValue.cholesterolMg
            potassiumMg = newValue.potassiumMg
        }
    }

    /// The timestamp for a food logged against `day`: now when that is today, else noon on
    /// that day, so a backdated entry sorts into its day whatever the time zone does.
    nonisolated static func timestamp(for day: Date, now: Date = .now, calendar: Calendar = .current) -> Date {
        if calendar.isDate(day, inSameDayAs: now) { return now }
        return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }

    init(date: Date = .now, name: String, kcal: Double, protein: Double = 0, carbs: Double = 0, fat: Double = 0, fibre: Double = 0,
         grams: Double? = nil, portionLabel: String? = nil, detail: NutrientDetail = NutrientDetail()) {
        self.date = date
        self.name = name
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fibre = fibre
        self.grams = grams
        self.portionLabel = portionLabel
        self.detail = detail
    }
}

@Model
final class UserSettings {
    var usesMetric: Bool
    /// The rep ranges the library's exercises run on (RepStyle). Changing it re-maps every
    /// exercise still on its default range; one the lifter edited is kept. Stored as the raw
    /// string: an enum attribute with a default crashes SwiftData's migration of an existing
    /// store (a dynamic-cast failure on the old row), a plain string with a default does not.
    var repStyleRaw: String = RepStyle.balanced.rawValue
    var repStyle: RepStyle {
        get { RepStyle(rawValue: repStyleRaw) ?? .balanced }
        set { repStyleRaw = newValue.rawValue }
    }
    var goal: Goal
    var goalRatePercentPerWeek: Double
    var proteinPerKgOverride: Double?
    var fatFloorPerKg: Double
    var activeProgramID: UUID?
    /// The built-in split chosen on installs that predate programs. `Seeder.ensurePrograms` reads
    /// it once to pick the active program, then clears it.
    @Attribute(originalName: "templateName") var legacyTemplateName: String?

    // Profile, used only for the provisional Mifflin-St Jeor estimate.
    var heightCm: Double
    var ageYears: Int
    var isMale: Bool
    var activityFactor: Double
    var assumedWeightKg: Double

    // Weekly check state.
    /// The calorie target set by the last weekly check, held until the next one (DESIGN.md §3.3).
    /// Nil while the target is still the formula estimate.
    var heldTargetKcal: Double? = nil
    /// The sum of every applied check's change. History only: the target no longer adds it.
    var cumulativeAdjustmentKcal: Double
    var lastAdjustmentDate: Date?
    /// Days (start of day) the lifter marked as not fully logged, left out of the expenditure
    /// estimate, and days far under the usual intake they marked as counted after all.
    var incompleteIntakeDays: [Date] = []
    var countedIntakeDays: [Date] = []
    var createdAt: Date
    /// Set when the first-run questions have been answered or skipped. Existing installs get
    /// `true` through migration, so only a fresh install sees onboarding.
    var hasCompletedOnboarding: Bool = true
    /// Morning nudge to log weight and food (LogReminders). Off until the lifter asks for it,
    /// because turning it on is what asks for notification permission.
    var remindersEnabled: Bool = false
    /// Minutes after midnight the reminder fires; 10:00 by default.
    var reminderMinutes: Int = LogReminders.defaultMinutes
    /// Reads HRV and resting heart rate from Health as a readiness input (HealthService).
    /// Off until the lifter asks for it, because turning it on is what asks for Health access.
    var heartReadinessEnabled: Bool = false
    /// Fills last night's sleep on the readiness check-in from Health (SleepRule).
    var sleepFromHealthEnabled: Bool = false
    /// Fills days with no typed weigh-in from Health's bodyweight samples (BodyweightImport).
    var bodyweightFromHealthEnabled: Bool = false
    /// Days (start of day) whose Health-filled weigh-in the lifter deleted. Health does not fill
    /// them again, or the delete would be undone on the next refresh.
    var dismissedHealthWeighInDays: [Date] = []
    /// Saves each finished workout to Health as strength training.
    var saveWorkoutsToHealthEnabled: Bool = false

    /// A program day picked on the Today tab in place of the next in rotation, until a workout
    /// starts. Stored so the widget shows the same day.
    var chosenDayID: UUID?
    /// Workouts a week the review counts against. 0 means the active program's number of days.
    var weeklySessionTarget: Int = 0
    /// Writes the CSV export to the app's folder in Files once a week (AutoBackup).
    var autoBackupEnabled: Bool = true
    /// Standard plates the lifter does not own, one list per unit ("2.5,35"), so switching units
    /// does not carry a pound choice onto kilogram plates (PlateMath). Empty: all of them.
    var missingPoundPlatesRaw: String = ""
    var missingKilogramPlatesRaw: String = ""
    /// Built-in program names already offered to this install, one per line (Seeder.ensurePrograms).
    var offeredBuiltInProgramsRaw: String = ""

    /// The plates the plate line loads from, in the current unit.
    var ownedPlates: [Double] {
        PlateMath.owned(metric: usesMetric, missing: usesMetric ? missingKilogramPlatesRaw : missingPoundPlatesRaw)
    }

    init() {
        usesMetric = false
        goal = .maintain
        goalRatePercentPerWeek = 0
        proteinPerKgOverride = nil
        fatFloorPerKg = NutritionEngine.defaultFatFloorPerKg
        activeProgramID = nil
        legacyTemplateName = nil
        heightCm = Units.cm(feet: 5, inches: 10)
        ageYears = 30
        isMale = true
        activityFactor = 1.5
        assumedWeightKg = Units.kg(fromLb: 180)
        cumulativeAdjustmentKcal = 0
        lastAdjustmentDate = nil
        createdAt = .now
        hasCompletedOnboarding = false
    }

    var proteinPerKg: Double { proteinPerKgOverride ?? goal.proteinPerKg }

    func activeProgram(in programs: [Program]) -> Program? {
        programs.first { $0.id == activeProgramID } ?? programs.first
    }

    /// The weekly target the review uses: the lifter's own, or one workout per program day.
    func weeklyTarget(in programs: [Program]) -> Int {
        if weeklySessionTarget > 0 { return weeklySessionTarget }
        return min(7, activeProgram(in: programs)?.days.count ?? 0)
    }
}
