import SwiftUI
import SwiftData
import Charts

/// Logs tape measurements for a day and shows each site's history (DESIGN.md §3.6).
struct MeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \MeasurementEntry.date) private var entries: [MeasurementEntry]
    @Query private var settingsList: [UserSettings]
    @State private var day = Calendar.current.startOfDay(for: .now)
    /// What is typed for `day`, in the lifter's unit.
    @State private var values: [MeasurementSite: Double] = [:]
    /// What `day` held when it was loaded or saved, to tell whether anything typed is unsaved.
    @State private var loadedValues: [MeasurementSite: Double] = [:]
    /// A day asked for while typed values were unsaved; the dialog asks what to do with them.
    @State private var pendingDay: Date?
    @State private var chartSite: MeasurementSite = .waist
    @State private var savedNote: String?
    @FocusState private var focused: MeasurementSite?

    private var metric: Bool { settingsList.first?.usesMetric ?? true }
    private var unit: String { metric ? "cm" : "in" }

    private func points(_ site: MeasurementSite) -> [DatedValue] {
        entries.filter { $0.siteRaw == site.rawValue }.map { DatedValue(date: $0.date, value: $0.cm) }
    }

    var body: some View {
        let measured = MeasurementSite.allCases.filter { !points($0).isEmpty }
        let shownSite = measured.contains(chartSite) ? chartSite : (measured.first ?? chartSite)
        List {
            Section {
                DatePicker("Day", selection: Binding(get: { day }, set: { requestDay($0) }), in: ...Date.now, displayedComponents: .date)
                ForEach(MeasurementSite.allCases) { site in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(site.label)
                            Text(site.hint).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        TextField(unit, value: Binding(get: { values[site] }, set: { values[site] = $0 }),
                                  format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospacedDigit())
                            .frame(width: 80)
                            .focused($focused, equals: site)
                            .accessibilityLabel("\(site.label) in \(metric ? "centimetres" : "inches")")
                        Text(unit).foregroundStyle(.secondary)
                    }
                }
                Button("Save", systemImage: "checkmark") {
                    // A number field hands its value over when editing ends, so end it first and
                    // save on the next turn of the run loop, or the last value typed is missed.
                    focused = nil
                    DispatchQueue.main.async { save() }
                }
                if let savedNote {
                    Text(savedNote).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Log")
            } footer: {
                Text("Fill in the ones you measure; every week or two is plenty. Same time of day, before eating, tape snug but not pressing. Clearing a field removes that day's reading.")
            }

            if !measured.isEmpty {
                Section {
                    Picker("Site", selection: Binding(get: { shownSite }, set: { chartSite = $0 })) {
                        ForEach(measured) { Text($0.label).tag($0) }
                    }
                    let series = points(shownSite)
                    if series.count >= 2 {
                        Chart {
                            ForEach(series, id: \.date) { p in
                                LineMark(x: .value("Date", p.date), y: .value(shownSite.label, Units.displayLength(p.value, metric: metric)))
                                PointMark(x: .value("Date", p.date), y: .value(shownSite.label, Units.displayLength(p.value, metric: metric)))
                            }
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 180)
                        .accessibilityLabel("\(shownSite.label) over time")
                    }
                    if let change = MeasurementTrend.change(series) {
                        MeasurementChangeRow(site: shownSite, change: change, metric: metric)
                    }
                } header: {
                    Text("Trend")
                }

                Section("History") {
                    let days = Array(Set(entries.map(\.date))).sorted(by: >)
                    ForEach(days, id: \.self) { date in
                        Button {
                            requestDay(date)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(date, format: .dateTime.day().month(.abbreviated).year())
                                Text(summary(for: date)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                        .swipeActions {
                            Button("Delete", role: .destructive) { delete(date) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Measurements")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = nil }
            }
        }
        .onAppear { load() }
        .onChange(of: day) { _, _ in load() }
        .confirmationDialog("Save the measurements you typed?",
                            isPresented: Binding(get: { pendingDay != nil }, set: { if !$0 { pendingDay = nil } }),
                            titleVisibility: .visible) {
            Button("Save") {
                save()
                switchToPending()
            }
            Button("Discard", role: .destructive) { switchToPending() }
        } message: {
            Text("They are for \(day.formatted(.dateTime.day().month(.abbreviated))) and have not been saved yet.")
        }
    }

    /// Moves to `date`, first asking about typed values that are not saved. The focused field
    /// hands its value over when editing ends, so editing is ended and the check runs a turn later.
    private func requestDay(_ date: Date) {
        focused = nil
        DispatchQueue.main.async {
            guard !Calendar.current.isDate(date, inSameDayAs: day) else { return }
            if normalized(values) != normalized(loadedValues) {
                pendingDay = date
            } else {
                day = date
            }
        }
    }

    private func switchToPending() {
        if let pendingDay { day = pendingDay }
        pendingDay = nil
    }

    /// A cleared field and one never filled read the same.
    private func normalized(_ values: [MeasurementSite: Double]) -> [MeasurementSite: Double] {
        values.filter { $0.value > 0 }
    }

    private func entriesOn(_ date: Date) -> [MeasurementEntry] {
        let start = Calendar.current.startOfDay(for: date)
        return entries.filter { $0.date == start }
    }

    private func summary(for date: Date) -> String {
        entriesOn(date).compactMap { entry in
            entry.site.map { "\($0.label) \(Units.length(entry.cm, metric: metric))" }
        }.joined(separator: " · ")
    }

    /// Fills the fields with what the chosen day already holds.
    private func load() {
        day = Calendar.current.startOfDay(for: day)
        var loaded: [MeasurementSite: Double] = [:]
        for entry in entriesOn(day) {
            if let site = entry.site { loaded[site] = Units.displayLength(entry.cm, metric: metric) }
        }
        values = loaded
        loadedValues = loaded
        savedNote = nil
    }

    /// One reading per site per day: a typed value replaces the day's reading, a cleared one removes it.
    private func save() {
        let existing = entriesOn(day)
        var saved = 0
        var removed = 0
        for site in MeasurementSite.allCases {
            let current = existing.first { $0.siteRaw == site.rawValue }
            if let typed = values[site], typed > 0 {
                let cm = metric ? typed : typed * Units.cmPerInch
                if let current { current.cm = cm } else { context.insert(MeasurementEntry(date: day, site: site, cm: cm)) }
                saved += 1
            } else if let current {
                context.delete(current)
                removed += 1
            }
        }
        context.saveOrLog()
        loadedValues = values
        var parts: [String] = []
        if saved > 0 { parts.append("Saved \(saved) measurement\(saved == 1 ? "" : "s")") }
        if removed > 0 { parts.append("\(saved > 0 ? "removed" : "Removed") \(removed)") }
        savedNote = parts.isEmpty ? "Nothing to save for this day." : parts.joined(separator: ", ") + "."
    }

    private func delete(_ date: Date) {
        for entry in entriesOn(date) { context.delete(entry) }
        context.saveOrLog()
        if Calendar.current.isDate(date, inSameDayAs: day) { load() }
    }
}

/// "82.5 cm · −1.2 cm in 4 weeks".
struct MeasurementChangeRow: View {
    var site: MeasurementSite
    var change: MeasurementChange
    var metric: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(site.label)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Units.length(change.latest.value, metric: metric)).monospacedDigit()
                if let delta = change.change, let from = change.from, abs(delta) >= 0.05 {
                    let weeks = Int((change.latest.date.timeIntervalSince(from) / (7 * 86_400)).rounded())
                    Text("\(delta >= 0 ? "+" : "−")\(Units.length(abs(delta), metric: metric)) in \(weeks) week\(weeks == 1 ? "" : "s")")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
