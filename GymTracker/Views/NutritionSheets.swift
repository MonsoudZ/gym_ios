import SwiftUI
import SwiftData
import Charts

/// Every weigh-in, newest first. Swipe to delete; tap one to bring its day up on the Nutrition
/// tab with the value in the field, ready to retype.
struct WeighInList: View {
    enum Destination: Hashable { case list }

    @Binding var shownDay: Date
    @Binding var weightText: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BodyweightEntry.date, order: .reverse) private var weights: [BodyweightEntry]
    @Query private var settingsList: [UserSettings]
    private var metric: Bool { settingsList.first?.usesMetric ?? false }

    var body: some View {
        List {
            Section {
                ForEach(weights, id: \.persistentModelID) { entry in
                    Button {
                        shownDay = entry.date
                        weightText = Units.number(Units.display(entry.kg, metric: metric))
                        dismiss()
                    } label: {
                        HStack {
                            Text(Dates.weekday(entry.date))
                            Spacer()
                            if entry.fromHealth {
                                Image(systemName: "heart").foregroundStyle(.secondary).accessibilityLabel("From Health")
                            }
                            Text(Units.weight(entry.kg, metric: metric)).monospacedDigit()
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { offsets in
                    for index in offsets {
                        let entry = weights[index]
                        // Health would fill the day straight back in; remember that it was dismissed.
                        if entry.fromHealth, let settings = settingsList.first, !settings.dismissedHealthWeighInDays.contains(entry.date) {
                            settings.dismissedHealthWeighInDays.append(entry.date)
                        }
                        context.delete(entry)
                    }
                    context.saveOrLog()
                    LogReminders.refresh(context: context)
                }
            } footer: {
                Text("Tap a weigh-in to correct it, swipe to delete it. The trend and expenditure estimate update. A deleted Health weigh-in is not filled in again.")
            }
        }
        .navigationTitle("Weigh-ins")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AddIntakeView: View {
    var logDate: Date = .now
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var fibre: Double?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                numberField("Calories", $kcal, unit: "kcal")
                numberField("Protein", $protein, unit: "g")
                numberField("Carbs", $carbs, unit: "g")
                numberField("Fat", $fat, unit: "g")
                numberField("Fibre", $fibre, unit: "g")
            }
            .navigationTitle("Add food")
            .numberPadDoneButton()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(kcal == nil && protein == nil && carbs == nil && fat == nil)
                }
            }
        }
    }

    private func numberField(_ label: String, _ value: Binding<Double?>, unit: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).fieldWidth(90)
            Text(unit).foregroundStyle(.secondary)
        }
    }

    private func save() {
        let p = protein ?? 0, c = carbs ?? 0, f = fat ?? 0
        let energy = kcal ?? (4 * p + 4 * c + 9 * f)
        context.insert(IntakeEntry(date: IntakeEntry.timestamp(for: logDate), name: name.isEmpty ? "Food" : name,
                                   kcal: energy, protein: p, carbs: c, fat: f, fibre: fibre ?? 0))
        context.saveOrLog()
        LogReminders.refresh(context: context)
        dismiss()
    }
}
