import SwiftUI
import SwiftData
import Charts

struct ProgressTabView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    /// The nutrition snapshot's window, as on the Today tab, so the targets the review checks
    /// protein against are the ones shown there.
    @Query private var intake: [IntakeEntry]
    @Query(sort: \MeasurementEntry.date) private var measurements: [MeasurementEntry]
    @Environment(\.switchTab) private var switchTab

    init() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -NutritionService.intakeLookbackDays, to: .now) ?? .distantPast
        _intake = Query(filter: #Predicate<IntakeEntry> { $0.date >= cutoff })
    }

    private var completed: [WorkoutSession] { sessions.filter(\.isCompleted) }
    private var metric: Bool { settingsList.first?.usesMetric ?? false }
    /// `sessions` is sorted newest first, so this is the most recent completed one.
    private var lastSession: WorkoutSession? { sessions.first(where: \.isCompleted) }

    var body: some View {
        NavigationStack {
            List {
                if let lastSession {
                    if let settings = settingsList.first {
                        let histories = ReviewService.histories(exercises)
                        let review = ReviewService.review(settings: settings, programs: programs, exercises: exercises,
                                                          completed: completed, weights: weights, intake: intake,
                                                          histories: histories)
                        Section {
                            NavigationLink { TrainingReviewView(review: review, metric: metric) } label: {
                                ReviewSummary(review: review)
                            }
                            .accessibilityIdentifier("weeklyReviewLink")
                        } header: {
                            Text("This week")
                        }
                        if let block = ReviewService.block(settings: settings, programs: programs, exercises: exercises,
                                                           completed: completed, weights: weights, waist: measurements,
                                                           histories: histories) {
                            Section {
                                NavigationLink { BlockReviewView(block: block, metric: metric) } label: {
                                    BlockSummary(block: block, metric: metric)
                                }
                                .accessibilityIdentifier("blockReviewLink")
                            } header: {
                                Text("Last 12 weeks")
                            }
                        }
                    }
                    Section {
                        NavigationLink { SessionEditorView(session: lastSession) } label: {
                            LastSessionSummary(session: lastSession, metric: metric)
                        }
                    } header: {
                        Text("Last session")
                    } footer: {
                        Text("Tap to correct a set or delete the workout.")
                    }
                    Section {
                        VolumeChart(volume: PlanService.averageWeeklyVolume(completedSessions: completed))
                        NavigationLink("Week by week, per muscle") { MuscleVolumeHistoryView() }
                    } header: {
                        Text("Hard sets per muscle per week")
                    } footer: {
                        Text("Two-week average, as the Today tab reads it. Dashed lines: 10 sets minimum, 20 where returns flatten.")
                    }
                    Section("Lifts") {
                        let trained = exercises.filter { $0.sets.contains { $0.session?.isCompleted == true } }
                        ForEach(trained, id: \.persistentModelID) { exercise in
                            NavigationLink(value: exercise) { LiftRow(exercise: exercise, metric: metric) }
                        }
                    }
                } else {
                    EmptyState("No workouts yet", systemImage: "figure.strengthtraining.traditional",
                               description: "Finish a workout and it will show here, with your lifts and weekly volume.") {
                        Button("Start workout") { switchTab(.today) }
                    }
                }
            }
            .navigationTitle("Progress")
            .navigationDestination(for: Exercise.self) { ExerciseProgressView(exercise: $0) }
        }
    }
}

/// The most recent workout at a glance: when, which day, and each lift's top set with its verdict.
struct LastSessionSummary: View {
    var session: WorkoutSession
    var metric: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                Text(session.templateDayName).font(.headline)
                Text(session.date, format: .dateTime.weekday(.wide).day().month())
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text(session.templateDayName).font(.headline)
                    Spacer()
                    Text(session.date, format: .dateTime.weekday(.wide).day().month())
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
            Spacer()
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

struct VolumeChart: View {
    var volume: [Muscle: Double]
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
            Text("No completed sessions in the last two weeks.").foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(rows, id: \.muscle) { row in
                    BarMark(x: .value("Sets", row.sets), y: .value("Muscle", row.muscle.displayName))
                        .foregroundStyle(color(for: VolumeTracker.band(row.sets)))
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

struct ExerciseProgressView: View {
    var exercise: Exercise
    @Query private var settingsList: [UserSettings]
    @Query(filter: #Predicate<WorkoutSession> { $0.isCompleted }) private var completedSessions: [WorkoutSession]
    @Query(sort: \BodyweightEntry.date) private var weights: [BodyweightEntry]
    @State private var chartMode: ChartMode = .absolute
    @State private var showingGuide = false
    @State private var editingGoal = false

    private var metric: Bool { settingsList.first?.usesMetric ?? false }

    enum ChartMode: String, CaseIterable, Identifiable {
        case absolute, relative
        var id: Self { self }
    }

    static func points(for exercise: Exercise) -> [DatedValue] {
        exercise.sessionResults().compactMap { result in
            OneRepMax.best(from: result.sets).map { DatedValue(date: result.date, value: $0) }
        }
    }

    var body: some View {
        let history = exercise.sessionResults()
        let points = Self.points(for: exercise)
        let annotations = ProgressionEngine.annotate(history: history, config: exercise.config)
        let deloadDates = Set(annotations.filter { $0.deload != nil }.map(\.date))
        // e1RM ÷ trend bodyweight on each session's date; empty until a weight has been logged.
        let trend = NutritionEngine.trend(weights.map { DatedValue(date: $0.date, value: $0.kg) })
        let relative = RelativeStrength.series(e1RM: points, trend: trend)
        let showRelative = chartMode == .relative && relative.count >= 2
        let plotted = showRelative ? relative : points
        let goalE1RM = exercise.goal?.e1RM
        List {
            Section {
                if let latest = points.last {
                    latestRow(e1RM: latest, relative: relative.last(where: { $0.date == latest.date }))
                }
                if relative.count >= 2 {
                    Picker("Chart", selection: $chartMode) {
                        Text(metric ? "kg" : "lb").tag(ChartMode.absolute)
                        Text("× bodyweight").tag(ChartMode.relative)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                }
                if plotted.count >= 2 {
                    Chart {
                        ForEach(plotted, id: \.date) { p in
                            LineMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: showRelative)))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: showRelative)))
                        }
                        // The goal as an e1RM, so the gap to it is visible on the raw chart.
                        if !showRelative, let goalE1RM {
                            RuleMark(y: .value("Goal", display(goalE1RM)))
                                .foregroundStyle(.green)
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .annotation(position: .top, alignment: .leading) {
                                    Text("Goal").font(.caption2.weight(.medium)).foregroundStyle(.green)
                                }
                        }
                        // Deloads get a marker so a dip reads as a decision, not a bad day.
                        ForEach(plotted.filter { deloadDates.contains($0.date) }, id: \.date) { p in
                            PointMark(x: .value("Date", p.date), y: .value(yLabel, plot(p.value, relative: showRelative)))
                                .symbol(.diamond).symbolSize(120).foregroundStyle(.orange)
                                .annotation(position: .bottom, spacing: 4) {
                                    Text("Deload").font(.caption2.weight(.medium)).foregroundStyle(.orange)
                                }
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 220)
                    .accessibilityLabel(showRelative ? "Estimated 1RM as a multiple of bodyweight" : "Estimated 1RM")
                    .accessibilityValue({
                        let text: (DatedValue) -> String = { p in
                            showRelative ? "\(Units.number(plot(p.value, relative: true), maxFraction: 2)) times bodyweight"
                                         : Units.weight(p.value, metric: metric)
                        }
                        return "\(plotted.count) sessions, from \(text(plotted[0])) to \(text(plotted[plotted.count - 1]))"
                    }())
                } else {
                    Text("Two or more sessions with sets of 10 reps or fewer are needed for a trend.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Estimated 1RM")
            } footer: {
                Text(showRelative
                     ? "Epley e1RM divided by your trend bodyweight on the day."
                     : "Epley formula from your best set of 10 reps or fewer each session.")
            }

            Section("Change") {
                changeRow("4 weeks", points: points, relative: relative, days: 28)
                changeRow("12 weeks", points: points, relative: relative, days: 84)
            }

            goalSection(history: history)

            Section {
                ForEach(Array(zip(history, annotations)).reversed(), id: \.0.date) { result, note in
                    sessionLink(for: result) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(result.date, format: .dateTime.day().month())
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
                                Label("Stalled \(note.stallStreak) sessions", systemImage: "exclamationmark.triangle")
                                    .font(.caption.weight(.medium)).foregroundStyle(.orange)
                            }
                        }
                    }
                }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Tap a session to correct a mistyped set or delete it. The verdicts and the next prescription update.")
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Guide", systemImage: "info.circle") { showingGuide = true }
            }
        }
        .sheet(isPresented: $showingGuide) { ExerciseGuideSheet(exercise: exercise) }
        .sheet(isPresented: $editingGoal) { LiftGoalEditor(exercise: exercise, metric: metric) }
    }

    /// The lifter's target on this lift, how far there is to go, and when at the recent rate.
    @ViewBuilder private func goalSection(history: [SessionResult]) -> some View {
        Section {
            if let goal = exercise.goal {
                let status = GoalProjection.status(goal: goal, history: history, asOf: .now)
                HStack(alignment: .firstTextBaseline) {
                    Text("Goal")
                    Spacer()
                    Text("\(Units.weight(goal.weightKg, metric: metric)) × \(goal.reps)").bold().monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                if case .met = status.outcome {
                    Label("Reached", systemImage: "flag.checkered").foregroundStyle(.green)
                } else if let progress = status.progress, let current = status.currentE1RM, let target = goal.e1RM {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: progress)
                            .tint(.green)
                        Text("Estimated 1RM \(Units.weight(current, metric: metric)) of \(Units.weight(target, metric: metric))")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(status.text(formatWeight: { Units.weight($0, metric: metric) }))
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("Change goal", systemImage: "pencil") { editingGoal = true }
            } else {
                Button("Set a goal", systemImage: "flag") { editingGoal = true }
            }
        } header: {
            Text("Goal")
        } footer: {
            Text("A set you want to do, like 100 kg × 5. Progress is measured on estimated 1RM; it is reached when a working set gets there.")
        }
    }

    private func display(_ kg: Double) -> Double { metric ? kg : kg * Units.lbPerKg }

    private var yLabel: String { chartMode == .relative ? "× bodyweight" : "e1RM" }

    /// The ratio is unitless; only the raw e1RM needs converting for lb users.
    private func plot(_ value: Double, relative: Bool) -> Double { relative ? value : display(value) }

    /// Latest e1RM with its bodyweight multiple beside it, or a hint when no weight is logged yet.
    private func latestRow(e1RM: DatedValue, relative: DatedValue?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Latest")
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Units.estimate(e1RM.value, metric: metric)).bold().monospacedDigit()
                if let relative {
                    Text(RelativeStrength.label(relative.value))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                } else {
                    Text("Log a weigh-in to see it against bodyweight")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A history row opens its session for editing. The editor is a direct destination, not a
    /// value, because Today also shows this screen and routes `WorkoutSession` values to the live workout.
    @ViewBuilder private func sessionLink<Content: View>(for result: SessionResult, @ViewBuilder content: () -> Content) -> some View {
        if let session = completedSessions.first(where: { $0.id == result.sessionID }) {
            NavigationLink { SessionEditorView(session: session) } label: { content() }
        } else {
            content()
        }
    }

    private func deloadText(_ deload: DeloadMark) -> String {
        let drop = "Deloaded \(Units.number(deload.percentDrop, maxFraction: 0))%: \(Units.weight(deload.fromWeight, metric: metric)) → \(Units.weight(deload.toWeight, metric: metric))"
        return deload.stalledSessionsBefore > 0
            ? "\(drop), after stalling \(deload.stalledSessionsBefore) session\(deload.stalledSessionsBefore == 1 ? "" : "s")"
            : drop
    }

    @ViewBuilder private func changeRow(_ label: String, points: [DatedValue], relative: [DatedValue], days: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer()
            if let latest = points.last,
               let earlier = NutritionEngine.value(in: points, atOrBefore: Calendar.current.date(byAdding: .day, value: -days, to: latest.date)!) {
                let delta = latest.value - earlier.value
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Units.signedEstimate(delta, metric: metric))
                        .bold().monospacedDigit().foregroundStyle(delta >= 0 ? Color.green : Color.orange)
                    // Same window on the ratio, so a flat lift on a falling bodyweight shows as a gain.
                    if let latestRel = relative.last,
                       let earlierRel = NutritionEngine.value(in: relative, atOrBefore: Calendar.current.date(byAdding: .day, value: -days, to: latestRel.date)!) {
                        let relDelta = latestRel.value - earlierRel.value
                        Text("\(Units.signed(relDelta) { Units.number($0, maxFraction: 2) })× bodyweight")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(relDelta >= 0 ? Color.green : Color.orange)
                    }
                }
            } else {
                Text("Not enough history yet").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
