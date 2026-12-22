import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(sort: \Program.createdAt) private var programs: [Program]

    var body: some View {
        NavigationStack {
            Group {
                if let settings = settingsList.first {
                    SettingsForm(settings: settings, exercises: exercises, programs: programs)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Settings")
            // Declared once, unconditionally, at the stack root: inside the `if let` it could be
            // torn down on a query update and pop the pushed editor.
            .navigationDestination(for: Program.self) { ProgramEditorView(program: $0) }
        }
    }
}

private struct SettingsForm: View {
    @Bindable var settings: UserSettings
    var exercises: [Exercise]
    var programs: [Program]
    @State private var exportFiles: ExportFiles?
    @State private var exportError: String?
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    /// The trend weight, as the Nutrition tab uses it, so the protein grams here match.
    private var currentWeightKg: Double {
        NutritionEngine.trend(weights.map { DatedValue(date: $0.date, value: $0.kg) }).last?.value ?? settings.assumedWeightKg
    }
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Section {
                Picker("Active program", selection: Binding(
                    get: { settings.activeProgram(in: programs)?.id ?? UUID() },
                    set: { settings.activeProgramID = $0 })) {
                    ForEach(programs, id: \.id) { Text($0.name).tag($0.id) }
                }
                if let active = settings.activeProgram(in: programs) {
                    NavigationLink(value: active) {
                        Label("Edit \(active.name)", systemImage: "pencil")
                    }
                }
                NavigationLink { ProgramsListView() } label: {
                    Label("All programs", systemImage: "list.bullet.rectangle")
                }
            } header: {
                Text("Program")
            } footer: {
                Text("Programs are yours to edit: rename days, add or remove exercises, or build one from scratch.")
            }

            Section {
                let target = settings.weeklyTarget(in: programs)
                Stepper(value: Binding(get: { target > 0 ? target : 1 }, set: { settings.weeklySessionTarget = $0 }), in: 1...7) {
                    HStack {
                        Text("Workouts per week")
                        Spacer()
                        Text(target > 0 ? "\(target)" : "Not set").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                if settings.weeklySessionTarget > 0 {
                    let days = settings.activeProgram(in: programs)?.days.count ?? 0
                    if days > 0 {
                        Button("Use one per program day (\(min(7, days)))") { settings.weeklySessionTarget = 0 }
                            .font(.caption)
                    }
                }
            } header: {
                Text("Weekly target")
            } footer: {
                Text("What the weekly review counts against. Not set: one per program day.")
            }

            Section("Goal") {
                // In the setter, not an onChange, like Units and Rep ranges: a restore also sets the
                // goal, and must keep the rate, adjustment and protein it restored with it.
                Picker("Goal", selection: Binding(get: { settings.goal }, set: { goal in
                    guard goal != settings.goal else { return }
                    settings.goal = goal
                    settings.goalRatePercentPerWeek = goal.defaultRatePercentPerWeek
                    settings.cumulativeAdjustmentKcal = 0
                    settings.lastAdjustmentDate = .now   // a new goal gets a clean week before its first check
                    settings.proteinPerKgOverride = nil  // and its own protein (2.2 g/kg on a cut), DESIGN.md §3.4
                })) {
                    ForEach(Goal.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                if settings.goal != .maintain {
                    let range = settings.goal.rateRange
                    VStack(alignment: .leading) {
                        Text("Rate: \(Units.percent(settings.goalRatePercentPerWeek)) of bodyweight per week")
                        // A changed rate is a changed goal (DESIGN.md §3.3): the first check against it
                        // waits a week, rather than judging last week's trend by the new rate.
                        Slider(value: Binding(get: { settings.goalRatePercentPerWeek }, set: { rate in
                            guard rate != settings.goalRatePercentPerWeek else { return }
                            settings.goalRatePercentPerWeek = rate
                            settings.lastAdjustmentDate = .now
                        }), in: range, step: 0.05)
                            .accessibilityLabel("Rate of \(settings.goal.label.lowercased())")
                            .accessibilityValue("\(Units.percent(settings.goalRatePercentPerWeek)) of bodyweight per week")
                        Text(settings.goal == .cut
                             ? "Slower loss keeps more muscle (Garthe 2011). 0.5% is the default."
                             : "Faster than 0.5%/week is mostly fat in trained lifters.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Stepper(value: Binding(get: { settings.proteinPerKg },
                                       set: { settings.proteinPerKgOverride = $0 }),
                        in: 1.2...3.0, step: 0.1) {
                    HStack {
                        Text("Protein")
                        Spacer()
                        Text("\(Units.number(settings.proteinPerKg)) g/kg · \(Units.number(settings.proteinPerKg * currentWeightKg, maxFraction: 0)) g")
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                if settings.proteinPerKgOverride != nil {
                    Button("Use the evidence-based default (\(Units.number(settings.goal.proteinPerKg)) g/kg)") {
                        settings.proteinPerKgOverride = nil
                    }
                    .font(.caption)
                }
            }

            Section {
                if settings.usesMetric {
                    ProfileNumberField("Height", value: $settings.heightCm, unit: "cm", range: 120...230)
                } else {
                    HeightPickerRow(heightCm: $settings.heightCm)
                }
                ProfileNumberField("Age", value: Binding(get: { Double(settings.ageYears) },
                                                         set: { settings.ageYears = Int($0.rounded()) }),
                                   unit: "years", range: 14...100)
                Picker("Sex (for the formula)", selection: $settings.isMale) {
                    Text("Male").tag(true)
                    Text("Female").tag(false)
                }
                Picker("Activity outside training", selection: $settings.activityFactor) {
                    Text("Sedentary").tag(1.3)
                    Text("Light").tag(1.5)
                    Text("Moderate").tag(1.7)
                    Text("High").tag(1.9)
                }
                if settings.usesMetric {
                    ProfileNumberField("Starting weight", value: $settings.assumedWeightKg, unit: "kg", range: 35...250, fraction: 1)
                } else {
                    ProfileNumberField("Starting weight",
                                       value: Binding(get: { Units.lb(fromKg: settings.assumedWeightKg) },
                                                      set: { settings.assumedWeightKg = Units.kg(fromLb: $0) }),
                                       unit: "lb", range: 80...550)
                }
            } header: {
                Text("Profile")
            } footer: {
                Text("Used only for the provisional calorie estimate before the app has measured your expenditure. Tap a number to type it.")
            }

            UnitsSection(settings: settings)

            RepRangesSection(settings: settings)

            RemindersSection(settings: settings)

            HealthSection(settings: settings)

            Section {
                Button("Export to CSV", systemImage: "square.and.arrow.up") { export() }
                NavigationLink("Import from Strong or Hevy") { WorkoutImportView() }
                NavigationLink("Import nutrition data") { NutritionImportView() }
                NavigationLink("Restore programs, goals and settings") { SetupRestoreView() }
            } header: {
                Text("Data")
            } footer: {
                Text("Everything as CSV files, plus setup.json for programs, goals and settings. They restore into this app, so an export is also a backup.")
            }

            BackupSection(settings: settings)
        }
        .sheet(item: $exportFiles) { files in
            ShareSheet(items: files.urls)
        }
        .errorAlert("Export failed", message: $exportError)
    }

    private func export() {
        do {
            let urls = try CSVExport.writeFiles(context: context)
            guard !urls.isEmpty else { exportError = "There is nothing logged yet."; return }
            exportFiles = ExportFiles(urls: urls)
        } catch {
            exportError = error.localizedDescription
        }
    }
}
