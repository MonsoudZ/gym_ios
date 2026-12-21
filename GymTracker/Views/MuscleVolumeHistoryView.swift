import SwiftUI
import SwiftData
import Charts

/// Hard sets per week for one muscle over the last twelve calendar weeks, against the 10 / 20
/// bands (DESIGN.md §2.5). The Progress tab's chart is a two-week snapshot; this is the trend
/// behind it, so a muscle that has been under the minimum for a month is visible as such.
struct MuscleVolumeHistoryView: View {
    @Query(filter: #Predicate<WorkoutSession> { $0.isCompleted }) private var completedSessions: [WorkoutSession]
    @State private var muscle: Muscle?

    var body: some View {
        let history = PlanService.weeklyVolumeHistory(completedSessions: completedSessions)
        let trained = Muscle.allCases.filter { m in history.contains { ($0.sets[m] ?? 0) > 0 } }
        let selected = muscle.flatMap { trained.contains($0) ? $0 : nil } ?? trained.first
        List {
            if let selected {
                Section {
                    Picker("Muscle", selection: Binding(get: { selected }, set: { muscle = $0 })) {
                        ForEach(trained) { Text($0.displayName).tag($0) }
                    }
                    chart(history, muscle: selected)
                        .frame(height: 200)
                    if let average = VolumeTracker.averageOfFullWeeks(history, muscle: selected) {
                        let band = VolumeTracker.band(average)
                        HStack {
                            Text("Average per full week")
                            Spacer()
                            Text("\(Units.number(average)) sets · \(band.label.lowercased())")
                                .monospacedDigit().foregroundStyle(band == .ok ? Color.secondary : Color.orange)
                        }
                        .accessibilityElement(children: .combine)
                        let full = history.filter { !$0.isCurrent }
                        let inRange = full.filter { VolumeTracker.band($0.sets[selected] ?? 0) == .ok }.count
                        HStack {
                            Text("Weeks in the 10–20 band")
                            Spacer()
                            Text("\(inRange) of \(full.count)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } footer: {
                    Text("Working sets, weighted by how much each exercise trains the muscle (bench counts 1 for chest, 0.5 for triceps). This week is drawn lighter: it is not over. The bands are practical heuristics, not hard limits; some people grow well above 20.")
                }
            } else {
                Text("No working sets in the last 12 weeks.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Volume by week")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chart(_ history: [WeeklyVolume], muscle: Muscle) -> some View {
        Chart {
            ForEach(history, id: \.start) { week in
                let sets = week.sets[muscle] ?? 0
                BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Sets", sets))
                    .foregroundStyle(color(VolumeTracker.band(sets)).opacity(week.isCurrent ? 0.45 : 1))
            }
            RuleMark(y: .value("Minimum", VolumeTracker.minimumWeeklySets))
                .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            RuleMark(y: .value("High", VolumeTracker.highWeeklySets))
                .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .chartYScale(domain: 0...max(24, (history.map { $0.sets[muscle] ?? 0 }.max() ?? 0) + 2))
        .accessibilityLabel("\(muscle.displayName) hard sets per week")
        .accessibilityValue(history.map { Units.number($0.sets[muscle] ?? 0) }.joined(separator: ", "))
    }

    private func color(_ band: VolumeBand) -> Color {
        switch band {
        case .low: .orange
        case .ok: .accentColor
        case .high: .yellow
        }
    }
}
