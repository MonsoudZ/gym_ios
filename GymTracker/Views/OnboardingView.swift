import SwiftUI
import SwiftData

/// First launch only: units, goal and starting split, then an optional demo history. Everything
/// here can be changed later in Settings, and the sheet says so.
struct OnboardingView: View {
    @Bindable var settings: UserSettings
    var programs: [Program]
    var exercises: [Exercise]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private var builtIns: [Program] {
        BuiltInPrograms.all.compactMap { builtIn in programs.first { $0.name == builtIn.name } }
    }

    /// The built-ins by sessions a week, fewest first, so the choice starts from the days the
    /// lifter can train. Within a group they keep `BuiltInPrograms.all`'s order.
    private var builtInsByDays: [ProgramGroup] {
        Dictionary(grouping: builtIns, by: { $0.days.count })
            .sorted { $0.key < $1.key }
            .map { ProgramGroup(days: $0.key, programs: $0.value) }
    }

    private struct ProgramGroup: Identifiable {
        var days: Int
        var programs: [Program]
        var id: Int { days }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Three questions, then you are on the Today screen. All of this can be changed in Settings.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Units") {
                    Picker("Units", selection: $settings.usesMetric) {
                        Text("Pounds, feet and inches").tag(false)
                        Text("Kilograms and centimetres").tag(true)
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section {
                    Picker("Goal", selection: $settings.goal) {
                        ForEach(Goal.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: settings.goal) { _, goal in
                        settings.goalRatePercentPerWeek = goal.defaultRatePercentPerWeek
                    }
                } header: {
                    Text("Goal")
                } footer: {
                    Text(goalFooter)
                }
                Section {
                    Text("Pick by how many days a week you can train. Each day is one session, and the days repeat in order.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } header: {
                    Text("Starting split")
                }
                ForEach(builtInsByDays) { group in
                    Section {
                        ForEach(group.programs, id: \.id) { program in
                            programRow(program)
                        }
                    } header: {
                        Text(group.days == 1 ? "1 day a week" : "\(group.days) days a week")
                    } footer: {
                        if group.days == builtInsByDays.last?.days {
                            Text("You can edit the days and exercises, or build your own, later.")
                        }
                    }
                }
                Section {
                    Picker("Rep ranges", selection: $settings.repStyle) {
                        ForEach(RepStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } header: {
                    Text("How you train")
                } footer: {
                    Text(settings.repStyle.summary + " Changeable in Settings, and per exercise.")
                }
            }
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { finish() }
                }
            }
            .interactiveDismissDisabled()
        }
    }

    private var goalFooter: String {
        switch settings.goal {
        case .cut: "Lose about 0.5% of bodyweight a week; protein 2.2 g/kg. Slower loss keeps more muscle."
        case .maintain: "Hold weight while lifts go up; protein 1.8 g/kg."
        case .leanGain: "Gain about 0.25% of bodyweight a week; protein 1.8 g/kg. Faster than 0.5% is mostly fat."
        }
    }

    private func programRow(_ program: Program) -> some View {
        let isActive = settings.activeProgram(in: programs)?.id == program.id
        return Button {
            settings.activeProgramID = program.id
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(program.name)
                    if !program.summary.isEmpty {
                        Text(program.summary).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(splitSummary(program)).font(.caption).foregroundStyle(.secondary)
                    Text(ProgramAnalysis.headline(program.analysis(exercises: exercises)))
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                Spacer()
                if isActive {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func splitSummary(_ program: Program) -> String {
        "Days: " + program.orderedDays.map(\.name).joined(separator: ", ")
    }

    private func finish() {
        Seeder.applyUnits(metric: settings.usesMetric, context: context)
        Seeder.applyRepStyle(from: .balanced, to: settings.repStyle, context: context)
        settings.hasCompletedOnboarding = true
        context.saveOrLog()
        dismiss()
    }
}
