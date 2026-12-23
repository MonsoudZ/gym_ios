import SwiftUI
import SwiftData
import Charts

/// The most recent workout at a glance: when, which day, and each lift's top set with its verdict.
struct LastSessionSummary: View {
    var session: WorkoutSession
    var metric: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                Text(session.templateDayName).font(.headline)
                Text(Dates.weekday(session.date))
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text(session.templateDayName).font(.headline)
                    Spacer()
                    Text(Dates.weekday(session.date))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            ForEach(session.orderedExercises, id: \.persistentModelID) { exercise in
                let sets = session.sets(for: exercise).map(\.logged)
                let verdict = ProgressionEngine.verdict(for: sets, config: exercise.config)
                let setsText = Units.sets(sets, metric: metric, rpe: false)
                // Name and verdict on one line, the sets beneath: three columns squeezed every
                // name and set list onto two lines anyway.
                VStack(alignment: .leading, spacing: 2) {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(exercise.name)
                        VerdictBadge(verdict: verdict, font: .subheadline)
                    } else {
                        HStack(alignment: .firstTextBaseline) {
                            Text(exercise.name)
                            Spacer()
                            VerdictBadge(verdict: verdict)
                        }
                    }
                    if !setsText.isEmpty {
                        Text(setsText).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }
}

struct LiftRow: View {
    var exercise: Exercise
    var metric: Bool

    var body: some View {
        let history = exercise.sessionResults()
        let points = ReviewService.e1RMPoints(history)
        let status = TrainingReview.liftStatuses(
            [LiftStatusInput(name: exercise.name, e1RM: points, isStalled: false, lastTrained: points.last?.date ?? .distantPast)],
            asOf: .now).first
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                if let change = status?.change, abs(change) >= 0.05, let first = points.first, let latest = points.last {
                    // A lift younger than four weeks is measured from its first session.
                    let span = latest.date.timeIntervalSince(first.date) >= Double(TrainingReview.liftWindowDays) * 86_400 ? "in 4 weeks" : "since starting"
                    Text("\(Units.signedEstimate(change, metric: metric)) \(span)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(change > 0 ? Color.green : Color.secondary)
                }
                if let goal = exercise.goal {
                    let goalStatus = GoalProjection.status(goal: goal, history: history, asOf: .now)
                    if case .met = goalStatus.outcome {
                        Label("Goal reached", systemImage: "flag.checkered").font(.caption).foregroundStyle(.green)
                    } else if let progress = goalStatus.progress {
                        Label("Goal \(Units.weight(goal.weightKg, metric: metric)) × \(goal.reps) · \(Units.number(progress * 100, maxFraction: 0))%",
                              systemImage: "flag")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 8)
            Sparkline(points: points, rising: (status?.change ?? 0) > 0)
            if let latest = points.last {
                VStack(alignment: .trailing) {
                    Text(Units.estimate(latest.value, metric: metric)).font(.body.monospacedDigit())
                    Text("est. 1RM").font(.caption2).foregroundStyle(.secondary)
                }
            } else if let last = history.last,
                      let top = last.sets.filter({ !$0.isWarmup && $0.reps > 0 }).max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) {
                // Trained above 10 reps, where there is no e1RM (§2.1): the best set last time instead.
                VStack(alignment: .trailing) {
                    Text("\(Units.weight(top.weight, metric: metric)) × \(top.reps)").font(.body.monospacedDigit())
                    Text("last top set").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The last 12 weeks of a lift's estimated 1RM as a bare line: its shape at a glance, with the
/// numbers beside it. Nothing is drawn with fewer than three sessions to join.
struct Sparkline: View {
    var points: [DatedValue]
    var rising: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var recent: [DatedValue] {
        guard let last = points.last else { return [] }
        let start = last.date.addingTimeInterval(-84 * 86_400)
        return points.filter { $0.date >= start }
    }

    var body: some View {
        let shown = recent
        if shown.count >= 3, !dynamicTypeSize.isAccessibilitySize,
           let low = shown.map(\.value).min(), let high = shown.map(\.value).max() {
            // Padded so a flat lift draws a flat line mid-height, not along the bottom.
            let pad = max((high - low) * 0.15, 1)
            Chart(shown, id: \.date) { point in
                LineMark(x: .value("Date", point.date), y: .value("e1RM", point.value))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(rising ? Color.green : Color.gray)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: (low - pad)...(high + pad))
            .chartLegend(.hidden)
            .frame(width: 56, height: 24)
            .accessibilityHidden(true)
        }
    }
}

struct VolumeChart: View {
    var volume: [Muscle: Double]
    var emptyText = "No completed sessions in the last two weeks."
    /// Height per muscle row, grown with the text size so larger names are not clipped.
    @ScaledMetric(relativeTo: .caption) private var rowHeight: CGFloat = 26

    private var rows: [(muscle: Muscle, sets: Double)] {
        Muscle.allCases.compactMap { m in
            guard let v = volume[m], v > 0 else { return nil }
            return (m, v)
        }
    }

    var body: some View {
        if rows.isEmpty {
            Text(emptyText).foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(rows, id: \.muscle) { row in
                    BarMark(x: .value("Sets", row.sets), y: .value("Muscle", row.muscle.displayName))
                        .foregroundStyle(color(for: VolumeTracker.band(row.sets)))
                        .cornerRadius(3)
                        .annotation(position: .trailing) {
                            let band = VolumeTracker.band(row.sets)
                            Text(band.shortLabel.isEmpty ? Units.number(row.sets) : "\(Units.number(row.sets)) · \(band.shortLabel)")
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                }
                RuleMark(x: .value("Minimum", VolumeTracker.minimumWeeklySets))
                    .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                RuleMark(x: .value("High", VolumeTracker.highWeeklySets))
                    .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXScale(domain: 0...max(24, (rows.map(\.sets).max() ?? 0) + 4))
            .frame(height: CGFloat(rows.count) * rowHeight + 30)
            .accessibilityLabel("Weekly hard sets per muscle")
            .accessibilityValue(rows.map { "\($0.muscle.displayName) \(Units.number($0.sets)), \(VolumeTracker.band($0.sets).label.lowercased())" }.joined(separator: ". "))
        }
    }

    private func color(for band: VolumeBand) -> Color {
        switch band {
        case .low: .orange
        case .ok: .accentColor
        case .high: .yellow
        }
    }
}
