import SwiftUI
import SwiftData

/// Shown once when a workout is finished: how it went, the records it broke, and what each lift
/// does next time (DESIGN.md §4, "After a workout"). Everything on it is derived from the stored
/// sets, so it agrees with the lift's history and the Today plan.
struct WorkoutSummaryView: View {
    var session: WorkoutSession
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [UserSettings]
    @Query(filter: #Predicate<WorkoutSession> { $0.isCompleted }) private var completedSessions: [WorkoutSession]

    private var metric: Bool { settingsList.first?.usesMetric ?? true }
    private func format(_ kg: Double) -> String { Units.weight(kg, metric: metric) }

    var body: some View {
        let report = ReviewService.report(for: session)
        let byName = Dictionary(report.lifts.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        let volume = PlanService.averageWeeklyVolume(completedSessions: completedSessions)
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(report.headline(formatWeight: format))
                            .font(.title3.weight(.semibold))
                        Text(statsLine(report))
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }

                if !report.records.isEmpty {
                    Section("Personal records") {
                        ForEach(Array(report.records.enumerated()), id: \.offset) { _, item in
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(item.lift) · \(item.record.label)").font(.subheadline.weight(.medium))
                                    Text(item.record.text(formatWeight: format))
                                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }

                Section {
                    ForEach(session.orderedExercises, id: \.persistentModelID) { exercise in
                        if let lift = byName[exercise.name] {
                            liftRow(exercise, lift: lift, volume: volume)
                        }
                    }
                } header: {
                    Text("Lifts")
                } footer: {
                    Text("Next time is what the Today tab will prescribe, before any readiness adjustment on the day.")
                }
            }
            .navigationTitle("Workout complete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func liftRow(_ exercise: Exercise, lift: LiftReport, volume: [Muscle: Double]) -> some View {
        let working = session.sets(for: exercise).filter { !$0.isWarmup && $0.reps > 0 }
        // "100 kg × 8, 8, 7" when every set was at one weight; each set in full when they differ.
        let oneWeight = Set(working.map(\.weight)).count <= 1
        let setsText = oneWeight
            ? working.first.map { first in "\(format(first.weight)) × " + working.map { "\($0.reps)" }.joined(separator: ", ") } ?? ""
            : working.map { "\(format($0.weight)) × \($0.reps)" }.joined(separator: ", ")
        let next = PlanService.prescription(for: exercise, readiness: nil, weeklyVolume: volume, metric: metric)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(exercise.name).font(.body.weight(.medium))
                Spacer()
                VerdictBadge(verdict: lift.verdict)
            }
            if lift.topSet != nil {
                Text(setsText + changeText(lift))
                    .font(.subheadline.monospacedDigit())
            }
            Text(nextText(next))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func changeText(_ lift: LiftReport) -> String {
        guard let change = lift.e1RMChange, abs(change) >= 0.05 else { return "" }
        return " · e1RM \(change > 0 ? "+" : "−")\(format(abs(change)))"
    }

    private func nextText(_ p: Prescription) -> String {
        var line = "Next time: \(format(p.weight)) · \(p.setCount) × \(p.repRangeLow)–\(p.repRangeHigh)"
        if let action = p.stallAction { line += " · \(action.label.lowercased())" }
        return line
    }

    private func statsLine(_ report: SessionReport) -> String {
        var parts: [String] = []
        if let duration = ReviewService.duration(of: session) {
            let minutes = Int((duration / 60).rounded())
            parts.append(minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min")
        }
        parts.append("\(report.workingSets) working set\(report.workingSets == 1 ? "" : "s")")
        let lifted = metric ? report.tonnage : Units.lb(fromKg: report.tonnage)
        if lifted > 0 { parts.append("\(Units.number(lifted, maxFraction: 0)) \(metric ? "kg" : "lb") lifted") }
        return parts.joined(separator: " · ")
    }
}
