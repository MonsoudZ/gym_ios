import SwiftUI

/// A signed change in the lifter's unit: "+2.5 kg", "−1.2 cm", "no change".
private func signed(_ value: Double, format: (Double) -> String) -> String {
    abs(value) < 0.05 ? "no change" : "\(value > 0 ? "+" : "−")\(format(abs(value)))"
}

private func signedPercent(_ value: Double) -> String {
    abs(value) < 0.05 ? "0%" : "\(value > 0 ? "+" : "−")\(Units.number(abs(value), maxFraction: 1))%"
}

/// The Progress tab's "Last 12 weeks" card: the headline and the three numbers beside it.
struct BlockSummary: View {
    var block: BlockReview
    var metric: Bool

    private var facts: String {
        var parts = ["\(Units.number(block.averagePerWeek, maxFraction: 1)) workouts a week"]
        if let bodyweight = block.bodyweight {
            parts.append("weight \(signed(bodyweight.change) { Units.weight($0, metric: metric) })")
        }
        if let waist = block.waist {
            parts.append("waist \(signed(waist.change) { Units.length($0, metric: metric) })")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(block.headline).font(.subheadline.weight(.medium))
            } icon: {
                Image(systemName: block.liftsUp > 0 ? "arrow.up.right.circle.fill" : "arrow.right.circle")
                    .foregroundStyle(block.liftsUp > 0 ? Color.green : Color.secondary)
            }
            Text(facts).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The twelve weeks in full (DESIGN.md §4, "Last 12 weeks"): each lift's best e1RM in the first
/// four weeks against its best in the last four, then bodyweight, waist and workouts over the block.
struct BlockReviewView: View {
    var block: BlockReview
    var metric: Bool

    var body: some View {
        List {
            Section {
                BlockSummary(block: block, metric: metric)
            } footer: {
                Text("\(block.start.formatted(.dateTime.day().month(.abbreviated))) – \(block.end.formatted(.dateTime.day().month(.abbreviated).year()))")
            }

            if !block.lifts.isEmpty {
                Section {
                    ForEach(block.lifts, id: \.name) { lift in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: icon(lift.direction))
                                .foregroundStyle(color(lift.direction))
                                .frame(width: 20)
                                .accessibilityHidden(true)
                            Text(lift.name)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(Units.weight(lift.e1RM.from.value, metric: metric)) → \(Units.weight(lift.e1RM.to.value, metric: metric))")
                                    .font(.subheadline.monospacedDigit())
                                if let percent = lift.e1RM.percent {
                                    Text(signedPercent(percent))
                                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Estimated 1RM")
                } footer: {
                    Text("Best estimate in the first four weeks against the best in the last four. A change under \(Units.number(BlockReview.levelPercent, maxFraction: 0))% either way is counted as level: day-to-day form moves it that much. Only lifts trained at both ends are shown.")
                }
            }

            Section {
                LabeledContent("Workouts", value: "\(block.sessions)")
                LabeledContent("Per week", value: block.weeklyTarget > 0
                    ? "\(Units.number(block.averagePerWeek, maxFraction: 1)) of \(block.weeklyTarget)"
                    : Units.number(block.averagePerWeek, maxFraction: 1))
                if let bodyweight = block.bodyweight {
                    LabeledContent("Bodyweight (trend)") {
                        Text("\(Units.weight(bodyweight.from.value, metric: metric)) → \(Units.weight(bodyweight.to.value, metric: metric))")
                            .monospacedDigit()
                    }
                }
                if let waist = block.waist {
                    LabeledContent("Waist") {
                        Text("\(Units.length(waist.from.value, metric: metric)) → \(Units.length(waist.to.value, metric: metric))")
                            .monospacedDigit()
                    }
                }
            } header: {
                Text("Over the 12 weeks")
            } footer: {
                if block.bodyweight == nil || block.waist == nil {
                    Text("Weigh-ins, and a waist measurement, near both ends of the 12 weeks add them here, beside the lifts.")
                }
            }
        }
        .navigationTitle("Last 12 weeks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func icon(_ direction: BlockDirection) -> String {
        switch direction {
        case .up: "arrow.up.right"
        case .level: "arrow.right"
        case .down: "arrow.down.right"
        }
    }

    private func color(_ direction: BlockDirection) -> Color {
        switch direction {
        case .up: Color.green
        case .level: Color.secondary
        case .down: Color.orange
        }
    }
}
