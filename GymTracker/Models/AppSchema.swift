import SwiftData

/// Every model the store holds. The app and the tests build their containers from this one list,
/// so a new model cannot be added to one and missed in the other.
nonisolated enum AppSchema {
    static var schema: Schema {
        Schema([
            Exercise.self, WorkoutSession.self, SetEntry.self,
            BodyweightEntry.self, IntakeEntry.self, UserSettings.self, FoodItem.self,
            Program.self, ProgramDay.self, ReadinessEntry.self, AdjustmentEntry.self, SavedMeal.self, MeasurementEntry.self,
            CardioEntry.self,
        ])
    }
}
