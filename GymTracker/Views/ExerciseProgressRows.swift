import SwiftUI
import Charts

/// A lift's estimated 1RM over time, raw or as a multiple of bodyweight, with the goal drawn
/// as a line and deloads marked.
struct E1RMChart: View {
    var plotted: [DatedValue]
    /// Plotting e1RM ÷ trend bodyweight rather than the e1RM itself.
    var relative: Bool
    /// The goal as an e1RM, drawn on the raw chart only.
    var goal: Double?
    var deloadDates: Set<Date>
    var metric: Bool

    private var yLabel: String { relative ? "× bodyweight" : "e1RM" }

    private func display(_ kg: Double) -> Double { metric ? kg : kg * Units.lbPerKg }

    /// The ratio is unitless; only the raw e1RM needs converting for lb users.
    private func plot(_ value: Double, relative: Bool) -> Double { relative ? value : display(value) }

    var body: some View {
        Chart {
            ForEach(plotted, id: \.date) { p in
                LineMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: relative)))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: relative)))
            }
            // The goal as an e1RM, so the gap to it is visible on the raw chart.
            if !relative, let goal {
                RuleMark(y: .value("Goal", display(goal)))
                    .foregroundStyle(.green)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Goal").font(.caption2.weight(.medium)).foregroundStyle(.green)
                    }
            }
            // Deloads get a marker so a dip reads as a decision, not a bad day.
            ForEach(plotted.filter { deloadDates.contains($0.date) }, id: \.date) { p in
                PointMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: relative)))
                    .symbol(.diamond).symbolSize(120).foregroundStyle(.orange)
                    .annotation(position: .bottom, spacing: 4) {
                        Text("Deload").font(.caption2.weight(.medium)).foregroundStyle(.orange)
                    }
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 220)
        .accessibilityLabel(relative ? "Estimated 1RM as a multiple of bodyweight" : "Estimated 1RM")
        .accessibilityValue({
            let text: (DatedValue) -> String = { p in
                relative ? "\(Units.number(plot(p.value, relative: true), maxFraction: 2)) times bodyweight"
                         : Units.weight(p.value, metric: metric)
            }
            return "\(plotted.count) sessions, from \(text(plotted[0])) to \(text(plotted[plotted.count - 1]))"
        }())
    }
}

/// One session in a lift's history: its sets, verdict, and any miss reason, deload or stall.
struct SessionHistoryRow: View {
    var result: SessionResult
    var note: SessionAnnotation
    var metric: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(Dates.day(result.date))
                Spacer()
                VerdictBadge(verdict: note.verdict)
            }
            Text(Units.sets(result.sets, metric: metric))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            MissReasonLabel(annotation: note)
            if let deload = note.deload {
                Label(deloadText(deload), systemImage: StallAction.deload.systemImage)
                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
            } else if note.stallStreak >= ProgressionEngine.stallThreshold, !note.isExcused {
                Label("Stalled \(Units.count(note.stallStreak, "session"))", systemImage: "exclamationmark.triangle")
                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
            }
        }
    }

    private func deloadText(_ deload: DeloadMark) -> String {
        let drop = "Deloaded \(Units.number(deload.percentDrop, maxFraction: 0))%: \(Units.weight(deload.fromWeight, metric: metric)) → \(Units.weight(deload.toWeight, metric: metric))"
        return deload.stalledSessionsBefore > 0
            ? "\(drop), after stalling \(Units.count(deload.stalledSessionsBefore, "session"))"
            : drop
    }
}
