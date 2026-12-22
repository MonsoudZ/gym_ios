import SwiftUI
import SwiftData

/// Today's readiness check-in: sleep, very sore muscles, and this morning's heart reading from
/// Health. Collapses to a one-line summary once logged; `editing` reopens it.
struct ReadinessSection: View {
    /// Today's check-in, if anything has been entered or read from Health yet.
    var entry: ReadinessEntry?
    var settings: UserSettings?
    /// The muscles today's plan works, offered for soreness.
    var muscles: [Muscle]
    @Binding var editing: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        let logged = entry?.isLogged == true
        return Section {
            if logged, !editing, let entry {
                HStack {
                    Label(readinessSummary(entry), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .symbolRenderingMode(.multicolor)
                    Spacer()
                    Button("Edit") { editing = true }
                        .font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            } else {
                HStack {
                    Text("Sleep last night")
                    Spacer()
                    TextField("e.g. 7.5", value: sleepHours, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospacedDigit())
                        .fieldWidth(80)
                        .accessibilityLabel("Sleep last night in hours")
                    Text("h").foregroundStyle(.secondary)
                }
                if entry?.sleepFromHealth == true {
                    Text("From Health. Type over it if it is wrong.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if settings?.sleepFromHealthEnabled == true, entry?.sleepHours == nil {
                    Text("No sleep in Health for last night yet.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                let soreCount = entry?.soreMuscles.count ?? 0
                DisclosureGroup("Very sore in\(soreCount == 0 ? "" : " (\(soreCount))")") {
                    ForEach(muscles) { muscle in
                        Toggle(muscle.displayName, isOn: isSore(muscle))
                            .accessibilityHint("Marks \(muscle.displayName.lowercased()) as very sore today, which makes lifts that use it 5% lighter")
                    }
                }
                if logged {
                    Button("Done") { editing = false }
                        .font(.subheadline)
                }
            }
            if settings?.heartReadinessEnabled == true {
                heartRow
            }
        } header: {
            Text(logged ? "Readiness · logged for today" : "Readiness (optional)")
        } footer: {
            if !logged {
                Text(settings?.heartReadinessEnabled == true
                     ? "Under 6 h of sleep, a very sore working muscle, or a heart reading clearly below your usual, makes today 5% lighter."
                     : "Under 6 h of sleep, or a very sore working muscle, makes today 5% lighter.")
            }
        }
    }

    /// This morning's HRV and resting heart rate from Health, and why they did or did not
    /// change today's loads.
    @ViewBuilder private var heartRow: some View {
        if let heart = entry?.heart {
            VStack(alignment: .leading, spacing: 3) {
                Label(heartReading(heart), systemImage: heart.isLow ? "heart.slash" : "heart")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(heart.isLow ? .orange : .primary)
                Text(heartExplanation(heart))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            Label("No heart reading in Health yet today.", systemImage: "heart")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func heartReading(_ heart: HeartReadiness) -> String {
        var parts: [String] = []
        if let hrv = heart.hrvMs { parts.append("HRV \(Units.number(hrv, maxFraction: 0)) ms") }
        if let rhr = heart.restingHeartRate { parts.append("Resting HR \(Units.number(rhr, maxFraction: 0))") }
        return parts.joined(separator: " · ")
    }

    private func heartExplanation(_ heart: HeartReadiness) -> String {
        func range(_ b: HeartBaseline, _ unit: String) -> String {
            "\(Units.number(b.mean, maxFraction: 0)) ± \(Units.number(b.standardDeviation, maxFraction: 0))\(unit) over \(b.days) days"
        }
        if heart.hrvIsLow, let b = heart.hrvBaseline {
            return "HRV is more than one SD below your usual (\(range(b, " ms"))), so today is 5% lighter."
        }
        if heart.restingHeartRateIsHigh, let b = heart.restingHeartRateBaseline {
            return "Resting HR is more than one SD above your usual (\(range(b, ""))), so today is 5% lighter."
        }
        if heart.hrvBaseline == nil && heart.restingHeartRateBaseline == nil {
            return "Within range once \(HeartRateRule.minimumBaselineDays) days of readings have built a baseline."
        }
        return "Within your usual range. Loads unchanged."
    }

    private func readinessSummary(_ entry: ReadinessEntry) -> String {
        var parts: [String] = []
        if let sleep = entry.sleepHours { parts.append("Slept \(Units.number(sleep)) h\(entry.sleepFromHealth ? " (Health)" : "")") }
        let sore = entry.soreMuscles.map(\.displayName).sorted()
        if !sore.isEmpty { parts.append("Sore: \(sore.joined(separator: ", "))") }
        return parts.joined(separator: " · ")
    }

    /// The entry to write into, created on first input.
    private func entryForEditing() -> ReadinessEntry {
        if let entry { return entry }
        let created = ReadinessEntry(date: .now)
        context.insert(created)
        return created
    }

    private var sleepHours: Binding<Double?> {
        Binding(get: { entry?.sleepHours },
                set: { editing = true; entryForEditing().setTypedSleep($0); context.saveOrLog() })
    }

    private func isSore(_ muscle: Muscle) -> Binding<Bool> {
        Binding(get: { entry?.soreMuscles.contains(muscle) ?? false },
                set: { on in
                    editing = true
                    let target = entryForEditing()
                    var sore = target.soreMuscles
                    if on { sore.insert(muscle) } else { sore.remove(muscle) }
                    target.soreMuscles = sore
                    context.saveOrLog()
                })
    }
}
