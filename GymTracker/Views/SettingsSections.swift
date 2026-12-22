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
        } header: {
            Text("Units")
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
        } header: {
            Text("Reminders")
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
        } header: {
            Text("Health")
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
