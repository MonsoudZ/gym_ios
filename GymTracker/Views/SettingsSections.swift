import SwiftUI
import SwiftData

// The Settings form's self-contained sections. Side effects of a choice stay in its binding's
// setter, not an onChange, so a restore that sets the same values does not re-run them.

/// Pounds or kilograms; switching re-maps every exercise's increments.
struct UnitsSection: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context

    var body: some View {
        Section {
            // The exercises follow the lifter's pick here, in the setter, not in an onChange:
            // a restore also changes the setting, and must not have its exercises re-mapped.
            Picker("Units", selection: Binding(get: { settings.usesMetric }, set: { metric in
                guard metric != settings.usesMetric else { return }
                settings.usesMetric = metric
                Seeder.applyUnits(metric: metric, context: context)
            })) {
                Text("Pounds, feet and inches").tag(false)
                Text("Kilograms and centimetres").tag(true)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } footer: {
            Text("Weights are stored in kilograms and shown in your unit. Lift increments follow the unit: 5 lb and 10 lb plates, or 2.5 kg and 5 kg.")
        }
    }
}

/// The rep-range style; switching re-maps the ranges the lifter has not set by hand.
struct RepRangesSection: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context

    var body: some View {
        Section {
            Picker("Rep ranges", selection: Binding(get: { settings.repStyle }, set: { style in
                let old = settings.repStyle
                guard style != old else { return }
                settings.repStyle = style
                Seeder.applyRepStyle(from: old, to: style, context: context)
            })) {
                ForEach(RepStyle.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Rep ranges")
        } footer: {
            Text(settings.repStyle.summary + " Any exercise's range can still be set on its own from a program day; a range you set yourself is kept when this changes.")
        }
    }
}

/// The morning log reminder, and the way back to iOS Settings after a refusal.
struct RemindersSection: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    /// False after the lifter has refused notifications in iOS Settings.
    @State private var notificationsAllowed = true

    var body: some View {
        Section {
            Toggle("Morning log reminder", isOn: $settings.remindersEnabled)
            if settings.remindersEnabled {
                DatePicker("Remind me at", selection: reminderTime, displayedComponents: .hourAndMinute)
            }
            if !notificationsAllowed {
                Button("Notifications are off for GymTracker. Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.subheadline)
            }
        } footer: {
            Text("Only on days when today's weight or food is still missing. Logging both daily makes the calorie target adaptive sooner.")
        }
        .onChange(of: settings.remindersEnabled) { _, on in
            Task {
                // Turning the toggle back off after a refusal re-enters here with `on == false`;
                // that must not clear the hint that explains the refusal.
                guard on else { LogReminders.refresh(context: context); return }
                if await LogReminders.requestAuthorization() {
                    notificationsAllowed = true
                    LogReminders.refresh(context: context)
                } else {
                    notificationsAllowed = false
                    settings.remindersEnabled = false
                }
            }
        }
        .onChange(of: settings.reminderMinutes) { _, _ in LogReminders.refresh(context: context) }
    }

    private var reminderTime: Binding<Date> {
        Binding(get: { Calendar.current.date(byAdding: .minute, value: settings.reminderMinutes, to: Calendar.current.startOfDay(for: .now))! },
                set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    settings.reminderMinutes = (c.hour ?? 10) * 60 + (c.minute ?? 0)
                })
    }
}

/// Which Health readings the app uses, and saving workouts to Health.
struct HealthSection: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context
    /// False on devices without Health, where the toggles cannot stay on.
    @State private var healthAvailable = HealthService.isAvailable

    var body: some View {
        Section {
            Toggle("Heart rate", isOn: $settings.heartReadinessEnabled)
            Toggle("Sleep", isOn: $settings.sleepFromHealthEnabled)
            Toggle("Bodyweight", isOn: $settings.bodyweightFromHealthEnabled)
            Toggle("Save workouts", isOn: $settings.saveWorkoutsToHealthEnabled)
            if !healthAvailable {
                Text("Health is not available on this device.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        } footer: {
            Text("A morning well off your 7-day heart baseline makes today 5% lighter, never heavier. Sleep and bodyweight fill in what you haven't typed; what you type wins.")
        }
        .disabled(!healthAvailable)
        .onChange(of: settings.heartReadinessEnabled) { _, on in healthToggled(on) { settings.heartReadinessEnabled = false } }
        .onChange(of: settings.sleepFromHealthEnabled) { _, on in healthToggled(on) { settings.sleepFromHealthEnabled = false } }
        .onChange(of: settings.bodyweightFromHealthEnabled) { _, on in healthToggled(on) { settings.bodyweightFromHealthEnabled = false } }
        .onChange(of: settings.saveWorkoutsToHealthEnabled) { _, on in healthToggled(on) { settings.saveWorkoutsToHealthEnabled = false } }
    }

    /// Turning a Health feature on asks for that type's permission (types already decided are
    /// not asked again) and pulls what it reads; turning one off clears what it had filled in.
    private func healthToggled(_ on: Bool, revert: @escaping () -> Void) {
        Task {
            if on, !(await HealthService.requestAuthorization(for: settings)) {
                healthAvailable = false
                revert()
            }
            await HealthService.refresh(context: context)
        }
    }
}

/// The weekly backup to Files, and a manual one.
struct BackupSection: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context
    /// Read from disk when the section appears and after "Back up now".
    @State private var lastBackup: Date?
    @State private var backupMessage: String?

    var body: some View {
        Section {
            Toggle("Weekly backup", isOn: $settings.autoBackupEnabled)
            HStack {
                Text("Last backup")
                Spacer()
                Text(lastBackup.map { Dates.day($0) } ?? "None yet")
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Button("Back up now", systemImage: "externaldrive.badge.checkmark") { backUpNow() }
            if let backupMessage {
                Text(backupMessage).font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("Saved weekly to Files › On My iPhone › GymTracker › Backups (the last \(BackupSchedule.keep) are kept), which your iPhone's own backup includes. On a new phone, restore setup.json first, then import the CSV files.")
        }
        .onAppear { lastBackup = AutoBackup.lastBackup }
    }

    private func backUpNow() {
        do {
            let urls = try AutoBackup.run(context: context)
            backupMessage = urls.isEmpty ? "There is nothing logged yet." : "Saved \(Units.count(urls.count, "file"))."
        } catch {
            backupMessage = "Backup failed: \(error.localizedDescription)"
        }
        lastBackup = AutoBackup.lastBackup
    }
}

/// How many workouts a week the weekly review counts against.
struct WeeklyTargetSection: View {
    @Bindable var settings: UserSettings
    var programs: [Program]

    var body: some View {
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
    }
}

/// Cut, maintain or gain, its rate, and protein.
struct GoalSection: View {
    @Bindable var settings: UserSettings
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    /// The trend weight, as the Nutrition tab uses it, so the protein grams here match.
    private var currentWeightKg: Double {
        NutritionEngine.trend(weights.map { DatedValue(date: $0.date, value: $0.kg) }).last?.value ?? settings.assumedWeightKg
    }

    private var proteinReferenceKg: Double {
        NutritionEngine.proteinReferenceKg(bodyweightKg: currentWeightKg, heightCm: settings.heightCm)
    }

    /// A held target moves with the goal: the old rate's offset comes off and the new one goes on,
    /// so the measured part of it stays. A formula target recomputes on its own.
    private func shiftHeldTarget(toRate rate: Double) {
        guard let held = settings.heldTargetKcal else { return }
        let offset = { (r: Double) in NutritionEngine.dailyGoalOffsetKcal(ratePercentPerWeek: r, bodyweightKg: currentWeightKg) }
        settings.heldTargetKcal = held - offset(settings.goalRatePercentPerWeek) + offset(rate)
    }

    var body: some View {
        Section {
            // In the setter, not an onChange, like Units and Rep ranges: a restore also sets the
            // goal, and must keep the rate, adjustment and protein it restored with it.
            Picker("Goal", selection: Binding(get: { settings.goal }, set: { goal in
                guard goal != settings.goal else { return }
                shiftHeldTarget(toRate: goal.defaultRatePercentPerWeek)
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
                        shiftHeldTarget(toRate: rate)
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
                    Text("\(Units.number(settings.proteinPerKg)) g/kg · \(Units.number(settings.proteinPerKg * proteinReferenceKg, maxFraction: 0)) g")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if proteinReferenceKg < currentWeightKg - 0.05 {
                Text("Counted per kg of \(Units.weight(proteinReferenceKg, metric: settings.usesMetric)): your weight up to a BMI of 27 for your height. Protein needs follow lean mass, so per kg of total weight overshoots.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if settings.proteinPerKgOverride != nil {
                Button("Use the evidence-based default (\(Units.number(settings.goal.proteinPerKg)) g/kg)") {
                    settings.proteinPerKgOverride = nil
                }
                .font(.caption)
            }
        }
    }
}

/// Height, age, sex, activity and starting weight, for the provisional calorie estimate.
struct ProfileSection: View {
    @Bindable var settings: UserSettings

    var body: some View {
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
        } footer: {
            Text("Used only for the provisional calorie estimate before the app has measured your expenditure. Tap a number to type it.")
        }
    }
}

/// Export, imports and restore, then the weekly backup. A page of its own, not a section: the
/// share sheet and the error alert have to hang off the form, since a sheet attached to a row
/// or section inside a list is not reliably presented.
struct DataAndBackupPage: View {
    @Bindable var settings: UserSettings
    @Environment(\.modelContext) private var context
    @State private var exportFiles: ExportFiles?
    @State private var exportError: String?

    var body: some View {
        Form {
            dataSection
            BackupSection(settings: settings)
        }
        .sheet(item: $exportFiles) { files in
            ShareSheet(items: files.urls)
        }
        .errorAlert("Export failed", message: $exportError)
    }

    private var dataSection: some View {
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

/// Which standard plates the lifter owns, for the plate line on barbell lifts.
struct PlatesSection: View {
    @Bindable var settings: UserSettings

    var body: some View {
        let metric = settings.usesMetric
        let unit = metric ? "kg" : "lb"
        Section {
            ForEach(PlateMath.standardPlates(metric: metric), id: \.self) { plate in
                Toggle("\(Units.number(plate, maxFraction: 2)) \(unit)", isOn: owns(plate))
            }
        } header: {
            Text("Plates you own")
        } footer: {
            Text("Barbell lifts show what goes on each side of a \(Units.number(PlateMath.barWeight(metric: metric))) \(unit) bar, from these. Switch off any you don't have and the nearest weight they make is shown.")
        }
    }

    private func owns(_ plate: Double) -> Binding<Bool> {
        Binding(get: { settings.ownedPlates.contains(plate) }, set: { on in
            let metric = settings.usesMetric
            var missing = Set(PlateMath.standardPlates(metric: metric).filter { !settings.ownedPlates.contains($0) })
            if on { missing.remove(plate) } else { missing.insert(plate) }
            let raw = PlateMath.missingString(missing)
            if metric { settings.missingKilogramPlatesRaw = raw } else { settings.missingPoundPlatesRaw = raw }
        })
    }
}
