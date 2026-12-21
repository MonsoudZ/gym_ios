import SwiftUI
import SwiftData

/// Sets, changes or removes a lift's goal: a weight and the reps to do it for.
struct LiftGoalEditor: View {
    var exercise: Exercise
    var metric: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    /// In the lifter's unit.
    @State private var weight: Double?
    @State private var reps: Int

    init(exercise: Exercise, metric: Bool) {
        self.exercise = exercise
        self.metric = metric
        if let goal = exercise.goal {
            _weight = State(initialValue: Units.display(goal.weightKg, metric: metric))
            _reps = State(initialValue: goal.reps)
        } else {
            // A starting suggestion: about 10% over the heaviest working set so far, on the plate grid.
            let top = exercise.sessionResults().compactMap { ProgressionEngine.topWorkingWeight($0.sets) }.max()
            // Rounded in the lifter's own unit, so a pound user sees 245 lb, not 242.51.
            let step = metric ? max(exercise.increment, 0.5) : 5
            _weight = State(initialValue: top.map { ProgressionEngine.round(Units.display($0 * 1.1, metric: metric), toIncrement: step) })
            _reps = State(initialValue: exercise.repRangeLow)
        }
    }

    private var weightKg: Double? {
        guard let weight, weight > 0 else { return nil }
        return Units.kg(fromDisplay: weight, metric: metric)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("Weight", value: $weight, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospacedDigit())
                            .frame(width: 100)
                        Text(metric ? "kg" : "lb").foregroundStyle(.secondary)
                    }
                    Stepper(value: $reps, in: LiftGoal.repsRange) {
                        HStack {
                            Text("Reps")
                            Spacer()
                            Text("\(reps)").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(exercise.name)
                } footer: {
                    if let weightKg {
                        if let e1RM = LiftGoal(weightKg: weightKg, reps: reps).e1RM {
                            Text("Estimated 1RM \(Units.weight(e1RM, metric: metric)). Progress is measured against this, and the goal is reached when a working set gets to \(Units.weight(weightKg, metric: metric)) × \(reps).")
                        } else {
                            Text("Over 10 reps there is no trusted estimated 1RM, so there is no projection; the goal is reached when a working set gets there.")
                        }
                    }
                }
                if exercise.goal != nil {
                    Section {
                        Button("Remove goal", role: .destructive) {
                            exercise.goal = nil
                            context.saveOrLog()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(exercise.goal == nil ? "Set a goal" : "Change goal")
            .numberPadDoneButton()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let weightKg else { return }
                        exercise.goal = LiftGoal(weightKg: weightKg, reps: reps)
                        context.saveOrLog()
                        dismiss()
                    }
                    .disabled(weightKg == nil)
                }
            }
        }
    }
}
