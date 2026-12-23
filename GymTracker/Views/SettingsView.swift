import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Program.createdAt) private var programs: [Program]

    var body: some View {
        NavigationStack {
            Group {
                if let settings = settingsList.first {
                    SettingsForm(settings: settings, programs: programs)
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

/// The Settings hub: the program up top, since it changes most, then one row per area, each
/// with what it is set to now. Each area is its own page of the sections in SettingsSections.
private struct SettingsForm: View {
    @Bindable var settings: UserSettings
    var programs: [Program]

    var body: some View {
        Form {
            Section {
                Picker(selection: Binding(
                    get: { settings.activeProgram(in: programs)?.id ?? UUID() },
                    set: { settings.activeProgramID = $0 })) {
                    ForEach(programs, id: \.id) { Text($0.name).tag($0.id) }
                } label: {
                    Label { Text("Active program") } icon: { SettingsIcon("figure.strengthtraining.traditional", tint: .green) }
                }
                if let active = settings.activeProgram(in: programs) {
                    NavigationLink(value: active) {
                        Label { Text("Edit \(active.name)") } icon: { SettingsIcon("pencil", tint: .green) }
                    }
                }
                NavigationLink { ProgramsListView() } label: {
                    Label { Text("All programs") } icon: { SettingsIcon("list.bullet.rectangle", tint: .green) }
                }
            } header: {
                Text("Program")
            } footer: {
                Text("Programs are yours to edit: rename days, add or remove exercises, or build one from scratch.")
            }

            Section {
                page("Training", icon: "dumbbell.fill", tint: .blue, value: trainingValue) {
                    WeeklyTargetSection(settings: settings, programs: programs)
                    RepRangesSection(settings: settings)
                    PlatesSection(settings: settings)
                }
                page("Goal and nutrition", icon: "target", tint: .orange, value: goalValue) {
                    GoalSection(settings: settings)
                }
                page("Profile", icon: "person.fill", tint: .indigo) {
                    ProfileSection(settings: settings)
                }
                page("Units", icon: "ruler.fill", tint: .teal, value: settings.usesMetric ? "kg" : "lb") {
                    UnitsSection(settings: settings)
                }
            }

            Section {
                page("Reminders", icon: "bell.fill", tint: .red, value: reminderValue) {
                    RemindersSection(settings: settings)
                }
                page("Health", icon: "heart.fill", tint: .pink, value: healthValue) {
                    HealthSection(settings: settings)
                }
                NavigationLink {
                    DataAndBackupPage(settings: settings)
                        .navigationTitle("Data and backup")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    rowLabel("Data and backup", icon: "externaldrive.fill", tint: .gray,
                             value: settings.autoBackupEnabled ? "Weekly" : "Off")
                }
            }
        }
    }

    private func page<Content: View>(_ title: String, icon: String, tint: Color, value: String? = nil,
                                     @ViewBuilder content: @escaping () -> Content) -> some View {
        NavigationLink {
            Form { content() }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        } label: {
            rowLabel(title, icon: icon, tint: tint, value: value)
        }
    }

    private func rowLabel(_ title: String, icon: String, tint: Color, value: String?) -> some View {
        LabeledContent {
            if let value { Text(value).monospacedDigit() }
        } label: {
            Label { Text(title) } icon: { SettingsIcon(icon, tint: tint) }
        }
    }

    private var trainingValue: String? {
        let target = settings.weeklyTarget(in: programs)
        return target > 0 ? "\(target) a week" : nil
    }

    private var goalValue: String {
        settings.goal == .maintain ? settings.goal.label
            : "\(settings.goal.label) · \(Units.percent(settings.goalRatePercentPerWeek))/wk"
    }

    private var reminderValue: String {
        guard settings.remindersEnabled else { return "Off" }
        let time = Calendar.current.date(byAdding: .minute, value: settings.reminderMinutes, to: Calendar.current.startOfDay(for: .now)) ?? .now
        return time.formatted(date: .omitted, time: .shortened)
    }

    private var healthValue: String {
        let on = [settings.heartReadinessEnabled, settings.sleepFromHealthEnabled,
                  settings.bodyweightFromHealthEnabled, settings.saveWorkoutsToHealthEnabled].filter { $0 }.count
        return on == 0 ? "Off" : "\(on) on"
    }
}

/// A white symbol on a tinted rounded square, as the system Settings app draws its rows.
struct SettingsIcon: View {
    var systemImage: String
    var tint: Color
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 28

    init(_ systemImage: String, tint: Color) {
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}
