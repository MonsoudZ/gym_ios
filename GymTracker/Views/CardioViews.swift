import SwiftUI
import SwiftData

/// Which cardio sheet is open: a new session, or one to correct. Owned by the page, since a
/// sheet attached to a Section is unreliable.
enum CardioSheet: Identifiable {
    case new
    case edit(CardioEntry)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let entry): entry.id.uuidString
        }
    }

    var entry: CardioEntry? {
        if case .edit(let entry) = self { return entry }
        return nil
    }
}

/// The Progress tab's cardio card (DESIGN.md §2.8): the week against the activity guideline,
/// the last few sessions, and the button to log one.
struct CardioSection: View {
    @Query(sort: \CardioEntry.date, order: .reverse) private var entries: [CardioEntry]
    var metric: Bool
    @Binding var sheet: CardioSheet?

    var body: some View {
        let week = CardioRule.week(entries.map(\.session))
        Section {
            if !entries.isEmpty {
                CardioWeekRow(week: week, metric: metric)
            }
            ForEach(entries.prefix(3), id: \.persistentModelID) { entry in
                Button { sheet = .edit(entry) } label: { CardioRow(entry: entry, metric: metric) }
                    .foregroundStyle(.primary)
            }
            if entries.count > 3 {
                NavigationLink("All cardio (\(entries.count))") { CardioListView() }
            }
            Button("Log cardio", systemImage: "plus") { sheet = .new }
                .accessibilityIdentifier("logCardio")
        } header: {
            Text("Cardio")
        } footer: {
            Text(footer(week))
        }
    }

    private func footer(_ week: CardioRule.Week) -> String {
        var lines: [String] = []
        if week.hardMinutes > CardioRule.interferenceHardMinutes {
            lines.append("Over \(Units.number(CardioRule.interferenceHardMinutes, maxFraction: 0)) hard minutes this week. A lot of hard cardio, running most of all, starts to cost leg strength; keep it away from leg days, or make some of it easy.")
        }
        lines.append("Your calorie target already counts the cardio you usually do, because it is measured from what you eat and weigh. Don't add the calories it burned on top.")
        return lines.joined(separator: "\n\n")
    }
}

/// Minutes this week, and how far toward the guideline's 150.
struct CardioWeekRow: View {
    var week: CardioRule.Week
    var metric: Bool

    var body: some View {
        let goal = CardioRule.weeklyGuidelineMinutes
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Units.number(week.minutes, maxFraction: 0)) min")
                    .font(.title3.weight(.semibold).monospacedDigit())
                Text("in the last 7 days · \(Units.count(week.sessions, "session"))")
                    .font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            }
            ProgressView(value: min(week.guidelineMinutes, goal), total: goal)
                .tint(week.guidelineMinutes >= goal ? .green : .accentColor)
            Text(week.guidelineMinutes >= goal
                 ? "Past the 150-minute weekly guideline, counting a hard minute as two."
                 : "\(Units.number(week.guidelineMinutes, maxFraction: 0)) of the 150-minute weekly guideline, counting a hard minute as two.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// One session: its kind, when, and "32 min · 5.2 km · 6:09 /km".
struct CardioRow: View {
    var entry: CardioEntry
    var metric: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.kind.systemImage)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.kind.label).font(.body.weight(.medium))
                    Spacer()
                    Text(Dates.day(entry.date)).font(.caption).foregroundStyle(.secondary)
                }
                Text(CardioRule.summary(entry.session, metric: metric) + " · \(entry.effort.label.lowercased())")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every cardio session, newest first; tap to correct, swipe to delete.
struct CardioListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CardioEntry.date, order: .reverse) private var entries: [CardioEntry]
    @Query private var settingsList: [UserSettings]
    @State private var sheet: CardioSheet?

    private var metric: Bool { settingsList.first?.usesMetric ?? false }

    var body: some View {
        List {
            ForEach(entries, id: \.persistentModelID) { entry in
                Button { sheet = .edit(entry) } label: { CardioRow(entry: entry, metric: metric) }
                    .foregroundStyle(.primary)
            }
            .onDelete { offsets in
                for index in offsets { CardioLogSheet.delete(entries[index], in: context) }
                context.saveOrLog()
            }
        }
        .navigationTitle("Cardio")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Log cardio", systemImage: "plus") { sheet = .new }
            }
        }
        .sheet(item: $sheet) { CardioLogSheet(entry: $0.entry) }
    }
}

/// Logs a cardio session, or corrects one: what, when, how long, how far and how hard.
struct CardioLogSheet: View {
    var entry: CardioEntry?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [UserSettings]

    @State private var kind: CardioKind = .run
    @State private var date = Date.now
    @State private var minutes: Double?
    /// In the display unit: km or miles.
    @State private var distance: Double?
    @State private var effort: CardioEffort = .moderate
    /// Set once the lifter picks an effort, so changing the activity no longer changes it.
    @State private var effortChosen = false
    @State private var heartRate: Double?
    @State private var notes = ""
    @State private var loaded = false
    @State private var confirmDelete = false

    private enum Field: Hashable { case minutes, distance, heartRate }
    @FocusState private var focused: Field?

    private var metric: Bool { settingsList.first?.usesMetric ?? false }
    private var distanceUnit: String { metric ? "km" : "mi" }
    private var distanceKm: Double? {
        guard kind.hasDistance, let distance, distance > 0 else { return nil }
        return metric ? distance : distance * Units.kmPerMile
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Activity", selection: Binding(get: { kind }, set: { new in
                        kind = new
                        if !effortChosen { effort = new.usualEffort }
                    })) {
                        ForEach(CardioKind.allCases, id: \.self) { kind in
                            Label(kind.label, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                    DatePicker("Started", selection: $date, in: ...Date.now)
                }
                Section {
                    numberRow("Duration", value: $minutes, unit: "min", field: .minutes, label: "Duration in minutes")
                    if kind.hasDistance {
                        numberRow("Distance", value: $distance, unit: distanceUnit, field: .distance,
                                  label: "Distance in \(metric ? "kilometres" : "miles")", fraction: 2)
                    }
                } footer: {
                    if let minutes, minutes > 0, distanceKm != nil {
                        Text(CardioRule.summary(CardioSession(date: date, kind: kind, minutes: minutes,
                                                              distanceKm: distanceKm, effort: effort), metric: metric))
                            .monospacedDigit()
                    }
                }
                Section {
                    Picker("Effort", selection: Binding(get: { effort }, set: { effort = $0; effortChosen = true })) {
                        ForEach(CardioEffort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(effort.talkTest).font(.subheadline).foregroundStyle(.secondary)
                } header: {
                    Text("How hard")
                } footer: {
                    Text("By the talk test. Most cardio for a lifter is best easy: it builds fitness and recovery without getting in the way of the lifting.")
                }
                Section("Optional") {
                    numberRow("Average heart rate", value: $heartRate, unit: "bpm", field: .heartRate, label: "Average heart rate in beats per minute", fraction: 0)
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(1...4)
                }
                if entry != nil {
                    Section {
                        Button("Delete session", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(entry == nil ? "Log cardio" : "Cardio session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // A number field hands its value over when editing ends: end it, then save.
                        focused = nil
                        DispatchQueue.main.async { save() }
                    }
                    .disabled((minutes ?? 0) <= 0 && focused != .minutes)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
            .confirmationDialog("Delete this session?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let entry { Self.delete(entry, in: context) }
                    context.saveOrLog()
                    dismiss()
                }
            }
            .onAppear(perform: load)
        }
    }

    private func numberRow(_ title: String, value: Binding<Double?>, unit: String, field: Field,
                           label: String, fraction: Int = 1) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", value: value, format: .number.precision(.fractionLength(0...fraction)))
                .keyboardType(fraction == 0 ? .numberPad : .decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .fieldWidth(80)
                .focused($focused, equals: field)
                .accessibilityLabel(label)
            Text(unit).foregroundStyle(.secondary)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let entry else {
            effort = kind.usualEffort
            return
        }
        kind = entry.kind
        date = entry.date
        minutes = entry.minutes
        distance = entry.distanceKm.map { metric ? $0 : $0 / Units.kmPerMile }
        effort = entry.effort
        effortChosen = true
        heartRate = entry.averageHeartRate
        notes = entry.notes ?? ""
    }

    private func save() {
        guard let minutes, minutes > 0 else { return }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let target: CardioEntry
        if let entry {
            target = entry
            target.kind = kind
            target.date = date
            target.minutes = minutes
            target.distanceKm = distanceKm
            target.effort = effort
        } else {
            target = CardioEntry(date: date, kind: kind, minutes: minutes, distanceKm: distanceKm, effort: effort)
            context.insert(target)
        }
        target.averageHeartRate = heartRate.flatMap { $0 > 0 ? $0 : nil }
        target.notes = trimmed.isEmpty ? nil : trimmed
        context.saveOrLog()
        syncToHealth(target)
        dismiss()
    }

    /// Saved to Health like a workout when that is on; a corrected session replaces its old copy.
    private func syncToHealth(_ entry: CardioEntry) {
        guard settingsList.first?.saveWorkoutsToHealthEnabled == true else { return }
        let old = entry.healthWorkoutID
        let context = context
        Task {
            if let old { await HealthService.deleteWorkout(id: old) }
            entry.healthWorkoutID = await HealthService.saveCardio(entry)
            context.saveOrLog()
        }
    }

    /// Deletes a session and the workout it saved to Health, if any.
    static func delete(_ entry: CardioEntry, in context: ModelContext) {
        if let id = entry.healthWorkoutID {
            Task { await HealthService.deleteWorkout(id: id) }
        }
        context.delete(entry)
    }
}
