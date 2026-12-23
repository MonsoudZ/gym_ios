import SwiftUI
import SwiftData
import Charts

struct NutritionView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    @Query(sort: \IntakeEntry.date, order: .reverse) private var intake: [IntakeEntry]
    @Query private var settingsList: [UserSettings]
    @Query(sort: \AdjustmentEntry.date, order: .reverse) private var adjustments: [AdjustmentEntry]
    @Query(sort: \MeasurementEntry.date) private var measurements: [MeasurementEntry]

    @State private var showAddFood = false
    @State private var showSaveMeal = false
    @State private var weightText = ""
    @FocusState private var weightFieldFocused: Bool
    /// The day the food list and the weigh-in field refer to. Today by default; the arrows
    /// step back so a forgotten dinner or weigh-in can be put on the day it belongs to.
    @State private var shownDay = Calendar.current.startOfDay(for: .now)
    /// The day the tab last reset to today. The List reappears whenever the weigh-in list pops,
    /// and resetting on every appearance undid the day a tapped weigh-in had just chosen.
    @State private var lastResetDay = Calendar.current.startOfDay(for: .now)

    /// How far back the dashed goal reference on the bodyweight chart reaches.
    private static let goalReferenceWeeks = 4.0

    private var settings: UserSettings? { settingsList.first }
    private var calendar: Calendar { Calendar.current }
    private var today: Date { calendar.startOfDay(for: .now) }
    private var showingToday: Bool { shownDay == today }
    private var shownDayLabel: String {
        Dates.relativeDay(shownDay)
    }
    private var shownWeight: BodyweightEntry? { weights.first { $0.date == shownDay } }

    var body: some View {
        NavigationStack {
            List {
                if let settings {
                    let snap = NutritionService.snapshot(settings: settings, weights: weights, intake: intake)
                    // The weekly decision first when one is due, then what is used every day.
                    weeklyCheckSection(snap, settings: settings)
                    targetSection(snap, settings: settings)
                    daySection(snap, settings: settings)
                    bodyweightSection(snap, settings: settings)
                    expenditureSection(snap, settings: settings)
                    measurementsSection(snap, settings: settings)
                    Section {
                        NavigationLink {
                            NutritionGuideView()
                        } label: {
                            Label("How nutrition works", systemImage: "questionmark.circle")
                        }
                    }
                }
            }
            .navigationTitle("Nutrition")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add food", systemImage: "plus") { showAddFood = true }
                        .accessibilityLabel("Add food for \(shownDayLabel)")
                }
            }
            .sheet(isPresented: $showAddFood) { FoodSearchView(logDate: shownDay) }
            .sheet(isPresented: $showSaveMeal) { SaveMealView() }
            .navigationDestination(for: WeighInList.Destination.self) { _ in
                WeighInList(shownDay: $shownDay, weightText: $weightText)
            }
            // After midnight the remembered day would be "yesterday"; the tab reopens on today.
            // Only once per day: a pop back from the weigh-in list is not a new day.
            .onAppear {
                guard lastResetDay != today else { return }
                lastResetDay = today
                shownDay = today
                weightText = ""
            }
        }
    }

    /// Yesterday / today / a date, with arrows. Shared by the food list and the weigh-in field.
    private var dayPicker: some View {
        HStack {
            Button { step(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous day")
            Spacer()
            VStack(spacing: 2) {
                Text(shownDayLabel).font(.headline)
                if !showingToday {
                    Button("Back to today") { shownDay = today }.font(.caption)
                }
            }
            Spacer()
            Button { step(1) } label: { Image(systemName: "chevron.right") }
                .disabled(showingToday)
                .accessibilityLabel("Next day")
        }
        .buttonStyle(.borderless)
    }

    private func step(_ days: Int) {
        guard let day = calendar.date(byAdding: .day, value: days, to: shownDay), day <= today else { return }
        shownDay = day
        weightText = ""
    }

    private func targetSection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        // The ring says what is left; the target and where it came from sit under the card.
        Section {
            IntakeSummary(kcalEaten: snap.eatenToday.kcal, kcalTarget: snap.targetKcal, macros: [
                .init(name: "Protein", eaten: snap.eatenToday.protein, target: snap.macros.protein),
                .init(name: "Carbs", eaten: snap.eatenToday.carbs, target: snap.macros.carbs),
                .init(name: "Fat", eaten: snap.eatenToday.fat, target: snap.macros.fat),
                .init(name: "Fibre", eaten: snap.eatenToday.fibre, target: snap.macros.fibre),
            ])
        } header: {
            Text("Today")
        } footer: {
            Text("Target \(Units.number(snap.targetKcal, maxFraction: 0)) kcal. " + (snap.isProvisional
                 ? NutritionSnapshot.provisionalNote
                 : "Set by the weekly check from measured expenditure, \(settings.goal.label.lowercased()) at \(Units.percent(settings.goalRatePercentPerWeek))/week. It holds until the next check."))
        }
    }

    /// The week's calorie decision (DESIGN.md §3.3), at the top of the tab while it waits.
    @ViewBuilder private func weeklyCheckSection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        // A check applied today can be taken back for the rest of the day, unless something else
        // (a new goal in Settings) has moved the check date since.
        if let applied = adjustments.first, applied.previousCheckDate != nil, calendar.isDateInToday(applied.date),
           settings.lastAdjustmentDate == applied.date {
            Section {
                HStack {
                    Text(applied.kcal == 0
                         ? "Target held at \(Units.number(applied.targetKcalAfter ?? snap.targetKcal, maxFraction: 0)) kcal for the week."
                         : "Target now \(Units.number(applied.targetKcalAfter ?? snap.targetKcal, maxFraction: 0)) kcal (\(Units.signed(Double(applied.kcal)) { Units.number($0, maxFraction: 0) })).")
                    Spacer()
                    Button("Undo") {
                        settings.undoAdjustment(applied, in: context)
                        context.saveOrLog()
                    }
                }
            } header: {
                Text("Weekly check")
            }
        } else if let adj = snap.suggestedAdjustment {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    let newTarget = snap.targetKcal + Double(adj.kcal)
                    Text(adj.kcal == 0
                         ? "Hold at \(Units.number(snap.targetKcal, maxFraction: 0)) kcal"
                         : "\(Units.number(newTarget, maxFraction: 0)) kcal a day (\(Units.signed(Double(adj.kcal)) { Units.number($0, maxFraction: 0) }))")
                        .font(.headline)
                    if let measured = snap.measuredTargetKcal {
                        Text(settings.goalRatePercentPerWeek == 0
                             ? "Measured expenditure: \(Units.number(measured, maxFraction: 0)) kcal a day."
                             : "Measured expenditure \(Units.number(snap.baseKcal, maxFraction: 0)) kcal, \(Units.signed(measured - snap.baseKcal) { Units.number($0, maxFraction: 0) }) for your goal: \(Units.number(measured, maxFraction: 0)) kcal.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let note = adj.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    Button(adj.kcal == 0 ? "Hold and start next week" : "Apply and start next week") {
                        settings.applyAdjustment(adj, fromTargetKcal: snap.targetKcal,
                                                 trendRatePercentPerWeek: snap.trendRatePercentPerWeek ?? 0, in: context)
                        context.saveOrLog()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Weekly check")
            }
        }
    }

    @ViewBuilder private func expenditureSection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        Section("Expenditure") {
            if let est = snap.estimate {
                LabeledContent("Measured TDEE") { Text("\(Units.number(est.tdee, maxFraction: 0)) kcal").monospacedDigit() }
                LabeledContent("Confidence") { Text("\(est.confidence.label) · \(est.loggedDays) days").monospacedDigit() }
                LabeledContent("Trend change") { Text("\(Units.weight(est.weightChangeKg, metric: settings.usesMetric)) over \(est.spanDays) days").monospacedDigit() }
            } else {
                Text("Log intake and weight for at least 4 days to measure expenditure.")
                    .foregroundStyle(.secondary)
            }
            if let rate = snap.trendRatePercentPerWeek {
                LabeledContent("Trend rate") { Text("\(Units.percent(rate))/week vs goal \(Units.percent(settings.goalRatePercentPerWeek))").monospacedDigit() }
            }
            let recentExcluded = snap.excludedDays.filter { NutritionEngine.daysBetween($0, .now) <= 28 }
            if !recentExcluded.isEmpty {
                Text("\(recentExcluded.count) day\(recentExcluded.count == 1 ? "" : "s") in the last four weeks left out as not fully logged. Each is treated as an ordinary day rather than a day you ate little; change it under that day's food.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !adjustments.isEmpty {
                adjustmentHistory(settings: settings)
            }
        }
    }

    /// The last few weekly checks, newest first, so the direction of the adjustments can be read.
    @ViewBuilder private func adjustmentHistory(settings: UserSettings) -> some View {
        let recent = Array(adjustments.prefix(6))
        DisclosureGroup {
            ForEach(recent, id: \.persistentModelID) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(Dates.day(entry.date))
                        Spacer()
                        Text(entry.kcal == 0 ? "Held" : "\(Units.signed(Double(entry.kcal)) { Units.number($0, maxFraction: 0) }) kcal")
                            .monospacedDigit()
                            .foregroundStyle(entry.kcal == 0 ? .secondary : .primary)
                    }
                    Text("Trend \(Units.percent(entry.trendRatePercentPerWeek))/week vs goal \(Units.percent(entry.goalRatePercentPerWeek))"
                         + (entry.targetKcalAfter.map { " · target \(Units.number($0, maxFraction: 0)) kcal" } ?? ""))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        } label: {
            LabeledContent("Past checks") {
                Text("\(adjustments.count)").monospacedDigit()
            }
        }
    }

    private func bodyweightSection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        Section {
            HStack {
                TextField(showingToday ? "This morning's weight" : "Weight on \(shownDayLabel.lowercased())", text: $weightText)
                    .keyboardType(.decimalPad)
                    .font(.body.monospacedDigit())
                    .focused($weightFieldFocused)
                    .accessibilityLabel("Weight for \(shownDayLabel)")
                Text(settings.usesMetric ? "kg" : "lb").foregroundStyle(.secondary)
                Button(showingToday ? "Log today" : "Log") { logWeight(metric: settings.usesMetric) }
                    .disabled(Double(weightText.replacingOccurrences(of: ",", with: ".")) == nil)
            }
            if let shownWeight {
                LabeledContent(showingToday ? "Logged today" : "Logged \(shownDayLabel.lowercased())") {
                    Text("\(Units.weight(shownWeight.kg, metric: settings.usesMetric))\(shownWeight.fromHealth ? " · Health" : "")")
                        .monospacedDigit()
                }
                .font(.subheadline)
            }
            if snap.raw.count >= 2 {
                Chart {
                    ForEach(snap.raw, id: \.date) { p in
                        PointMark(x: .value("Date", p.date), y: .value("Scale", display(p.value, settings)))
                            .foregroundStyle(.secondary.opacity(0.5)).symbolSize(16)
                    }
                    ForEach(snap.trend, id: \.date) { p in
                        LineMark(x: .value("Date", p.date), y: .value("Trend", display(p.value, settings)))
                            .foregroundStyle(Color.accentColor).lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    // The goal rate as a dashed reference through the latest trend point, over the
                    // last few weeks only. Drawn across the whole history it towered over a year of
                    // weigh-ins, flattened the real trend, and at −1%/week over 100 weeks divided by zero.
                    if settings.goalRatePercentPerWeek != 0, let first = snap.trend.first, let last = snap.trend.last, first.date < last.date {
                        let referenceStart = max(first.date, last.date.addingTimeInterval(-Self.goalReferenceWeeks * 7 * 86_400))
                        let weeks = last.date.timeIntervalSince(referenceStart) / (7 * 86_400)
                        let startValue = last.value / (1 + settings.goalRatePercentPerWeek / 100 * weeks)
                        LineMark(x: .value("Date", referenceStart), y: .value("Goal", display(startValue, settings)), series: .value("Series", "Goal"))
                            .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        LineMark(x: .value("Date", last.date), y: .value("Goal", display(last.value, settings)), series: .value("Series", "Goal"))
                            .foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 200)
                .accessibilityLabel("Bodyweight chart")
                .accessibilityValue(snap.trend.first.map { first in
                    "\(snap.raw.count) weigh-ins. Trend from \(Units.weight(first.value, metric: settings.usesMetric)) on \(Dates.day(first.date)) to \(Units.weight(snap.latestWeightKg, metric: settings.usesMetric))"
                } ?? "")
                LabeledContent("Trend weight") { Text(Units.weight(snap.latestWeightKg, metric: settings.usesMetric)).monospacedDigit() }
                NavigationLink(value: WeighInList.Destination.list) {
                    Label("All weigh-ins (\(weights.count))", systemImage: "list.bullet")
                }
            } else {
                EmptyState("No trend yet", systemImage: "scalemass",
                           description: "Weigh in each morning. After two days the line shows your trend and the dots show the scale.") {
                    Button("Log weight") { weightFieldFocused = true }
                }
            }
        } header: {
            Text("Bodyweight")
        } footer: {
            if !showingToday {
                Text("The day picked under Food is the day this weigh-in is for.")
            }
        }
    }

    /// Each measured site's latest reading and four-week change, and the waist beside the weight
    /// over the same weeks (DESIGN.md §3.6).
    private func measurementsSection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        let changes: [(MeasurementSite, MeasurementChange)] = MeasurementSite.allCases.compactMap { site in
            let points = measurements.filter { $0.siteRaw == site.rawValue }.map { DatedValue(date: $0.date, value: $0.cm) }
            return MeasurementTrend.change(points).map { (site, $0) }
        }
        let waist = changes.first { $0.0 == .waist }?.1
        let weightDelta = waist.flatMap { MeasurementTrend.weightChange(over: $0, trend: snap.trend) }
        return Section {
            ForEach(changes, id: \.0) { site, change in
                MeasurementChangeRow(site: site, change: change, metric: settings.usesMetric)
            }
            if let waist, let waistDelta = waist.change, let weightDelta {
                Text("Over the same weeks: weight \(Units.signedWeight(weightDelta, metric: settings.usesMetric)), waist \(Units.signedLength(waistDelta, metric: settings.usesMetric)).")
                    .font(.subheadline)
            }
            NavigationLink {
                MeasurementsView()
            } label: {
                Label(changes.isEmpty ? "Log measurements" : "Log or edit measurements", systemImage: "ruler")
            }
        } header: {
            Text("Measurements")
        } footer: {
            Text("The scale can't tell muscle from fat; the tape shows where the weight is going. A guide, not a body-fat measurement.")
        }
    }

    private func daySection(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        Section {
            dayPicker
            let entries = intake.filter { calendar.isDate($0.date, inSameDayAs: shownDay) }
            if entries.isEmpty {
                // Inline rather than a full-page empty state: the tab has more below it.
                VStack(alignment: .leading, spacing: 6) {
                    Text(showingToday ? "Nothing logged today" : "Nothing logged").font(.headline)
                    Text(showingToday ? "Log what you eat and the target above fills in." : "Add what you ate on \(shownDayLabel.lowercased()) and the expenditure estimate uses it.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Add food", systemImage: "plus") { showAddFood = true }
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 4)
                }
                .padding(.vertical, 6)
            } else if !showingToday {
                let kcal = entries.reduce(0) { $0 + $1.kcal }
                let protein = entries.reduce(0) { $0 + $1.protein }
                LabeledContent("Day total") {
                    Text("\(Units.number(kcal, maxFraction: 0)) kcal · \(Units.number(protein, maxFraction: 0)) g protein").monospacedDigit()
                }
                .font(.subheadline)
            }
            ForEach(entries, id: \.persistentModelID) { entry in
                HStack {
                    VStack(alignment: .leading) {
                        Text(entry.name)
                        Text("\(entry.portionLabel.map { "\($0) · " } ?? "")\(entry.grams.map { "\(Units.number($0, maxFraction: 0)) g · " } ?? "")P \(Units.number(entry.protein, maxFraction: 0)) g · C \(Units.number(entry.carbs, maxFraction: 0)) g · F \(Units.number(entry.fat, maxFraction: 0)) g")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Units.number(entry.kcal, maxFraction: 0)) kcal").monospacedDigit()
                }
            }
            .onDelete { offsets in
                for index in offsets { context.delete(entries[index]) }
                context.saveOrLog()
                LogReminders.refresh(context: context)
            }
            if !entries.isEmpty {
                fullyLoggedToggle(snap, settings: settings)
                NavigationLink {
                    DayNutritionView(dayLabel: shownDayLabel, entries: entries, targets: snap.macros,
                                     kcalTarget: snap.targetKcal, isMale: settings.isMale)
                } label: {
                    Label("Full nutrition", systemImage: "list.bullet.rectangle")
                }
            }
            if !intake.isEmpty {
                Button("Save foods as a meal", systemImage: "square.stack") { showSaveMeal = true }
            }
        } header: {
            Text("Food")
        }
    }

    /// Whether the shown day counts toward the expenditure estimate (DESIGN.md §3.2). A day far
    /// under the usual intake is left out on its own; the toggle can count it back in, and any
    /// day can be marked as not fully logged.
    private func fullyLoggedToggle(_ snap: NutritionSnapshot, settings: UserSettings) -> some View {
        let day = calendar.startOfDay(for: shownDay)
        let autoPartial = snap.partialDays.contains(day)
        let counts = !snap.excludedDays.contains(day)
        return Toggle(isOn: Binding(get: { counts }, set: { on in
            settings.incompleteIntakeDays.removeAll { calendar.isDate($0, inSameDayAs: day) }
            settings.countedIntakeDays.removeAll { calendar.isDate($0, inSameDayAs: day) }
            if on {
                if autoPartial { settings.countedIntakeDays.append(day) }
            } else if !autoPartial {
                settings.incompleteIntakeDays.append(day)
            }
            context.saveOrLog()
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Fully logged")
                Text(autoPartial
                     ? "Far under your usual intake, so it's left out of the expenditure estimate. Turn on if this really was all you ate."
                     : counts
                     ? "Turn off if you forgot to log something, so the estimate doesn't read it as a day you ate little."
                     : "Left out of the expenditure estimate.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func display(_ kg: Double, _ settings: UserSettings) -> Double {
        settings.usesMetric ? kg : kg * Units.lbPerKg
    }

    private func logWeight(metric: Bool) {
        guard let value = Double(weightText.replacingOccurrences(of: ",", with: ".")) else { return }
        weightFieldFocused = false
        let kg = Units.kg(fromDisplay: value, metric: metric)
        if let existing = shownWeight {
            existing.kg = kg
            existing.fromHealth = false   // typed over: Health no longer updates this day
        } else {
            context.insert(BodyweightEntry(date: shownDay, kg: kg))
        }
        context.saveOrLog()
        LogReminders.refresh(context: context)
        weightText = ""
    }
}
