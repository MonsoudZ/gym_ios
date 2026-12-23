import SwiftUI
import SwiftData

struct WorkoutView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var settingsList: [UserSettings]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The rest that is running, started when a set is ticked done. Shared with the Live
    /// Activity, whose buttons act on it from outside this screen.
    private let timer = RestTimer.shared
    @State private var restsFinished = 0
    @State private var confirmPartialFinish = false
    @State private var confirmMissingRPE = false
    @State private var confirmDiscard = false
    @State private var showAddExercise = false
    @State private var swapping: Exercise?
    @State private var showingGuide: Exercise?
    /// Lifts missed in this workout, asked about once it is finished.
    @State private var missedLifts: [Exercise] = []
    /// The summary of a finished workout, shown after any missed-lift reasons.
    @State private var showingSummary = false
    /// Bumped by "Same as last set", for its haptic.
    @State private var repeatedSets = 0

    private var metric: Bool { settingsList.first?.usesMetric ?? false }

    var body: some View {
        List {
            progressStrip
            ForEach(session.orderedExercises, id: \.persistentModelID) { exercise in
                let exerciseSets = session.sets(for: exercise)
                Section {
                    tableHeader(exercise)
                    ForEach(Array(exerciseSets.enumerated()), id: \.element.persistentModelID) { index, set in
                        // Working sets are numbered among themselves, so warm-ups do not shift "set 1".
                        let workingNumber = exerciseSets.prefix(index + 1).filter { !$0.isWarmup }.count
                        SetRow(set: set, displayNumber: workingNumber, unit: metric ? "kg" : "lb", metric: metric) {
                            if !set.isWarmup { startRest(after: exercise) }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button(set.isWarmup ? "Working" : "Warm-up", systemImage: set.isWarmup ? "flame.fill" : "flame") {
                                set.isWarmup.toggle()
                                context.saveOrLog()
                            }
                            .tint(.orange)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(exerciseSets[index]) }
                        context.saveOrLog()
                    }
                    AdaptiveStack {
                        if exerciseSets.contains(where: { !$0.isWarmup && $0.reps > 0 }) {
                            // Once a set is in, repeating it is the usual next step.
                            Button("Same as last set", systemImage: "arrow.uturn.down") {
                                if session.repeatLastSet(for: exercise, in: context) != nil {
                                    context.saveOrLog()
                                    repeatedSets += 1
                                    startRest(after: exercise)
                                }
                            }
                            .accessibilityHint("Logs another set at the same weight, reps and RPE")
                        } else if !exerciseSets.contains(where: \.isWarmup),
                           let working = exerciseSets.first(where: { !$0.isWarmup }),
                           !WarmupRule.ramp(workingWeight: working.weight, increment: exercise.increment, metric: metric).isEmpty {
                            Button("Warm-up sets", systemImage: "flame") {
                                session.addWarmups(for: exercise, in: context, metric: metric)
                                context.saveOrLog()
                            }
                        }
                    } trailing: {
                        Button("Add set", systemImage: "plus") {
                            session.addSet(for: exercise, in: context)
                            context.saveOrLog()
                        }
                    }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                } header: {
                    // The name opens the guide as a sheet; the rest keeps running underneath,
                    // since the timer is shared and not owned by this screen.
                    exerciseHeader(exercise, sets: exerciseSets)
                } footer: {
                    // The swipe hint once, under the first lift, not repeated under every one.
                    let isFirst = exercise.persistentModelID == session.orderedExercises.first?.persistentModelID
                    let lines = [exercise.notes, supersetNote(exercise),
                                 isFirst ? "Swipe a set right to mark it a warm-up; warm-ups don't count as volume." : nil]
                        .compactMap { $0 }
                    if !lines.isEmpty { Text(lines.joined(separator: "\n")) }
                }
            }
            Section("Notes") {
                TextField("How did it go?", text: Binding(
                    get: { session.notes ?? "" },
                    set: { session.notes = $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }),
                    axis: .vertical)
                    .lineLimit(1...4)
                    .accessibilityLabel("Session notes")
            }
            Section {
                Button("Add exercise", systemImage: "plus.circle") { showAddExercise = true }
            }
        }
        .navigationTitle(session.templateDayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                // Prominent once every set is logged: finishing is then the next thing to do.
                if allLogged {
                    Button("Finish") { requestFinish() }.buttonStyle(.borderedProminent)
                } else {
                    Button("Finish") { requestFinish() }
                }
            }
        }
        .confirmationDialog("\(setsMissingRPE) logged set\(setsMissingRPE == 1 ? " has" : "s have") no RPE. Without it a set counts as RPE 10 and cannot progress the lift.",
                            isPresented: $confirmMissingRPE, titleVisibility: .visible) {
            Button("Go back and add RPE", role: .cancel) {}
            // Finishes here rather than opening the partial-sets question next: a second dialog
            // asked for while this one is closing is often dropped, and the tap did nothing.
            Button("Finish anyway") { finish() }
        } message: {
            if session.loggedSetCount < session.sets.count {
                Text("\(session.loggedSetCount) of \(session.sets.count) sets are logged; sets without reps will be removed.")
            }
        }
        .confirmationDialog("Finish with \(session.loggedSetCount) of \(session.sets.count) sets logged?",
                            isPresented: $confirmPartialFinish, titleVisibility: .visible) {
            Button("Finish workout") { finish() }
            Button("Keep logging", role: .cancel) {}
        } message: {
            Text("Sets without reps will be removed from this workout.")
        }
        .confirmationDialog("No sets logged. Discard this workout?",
                            isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { finish() }
            Button("Keep logging", role: .cancel) {}
        }
        .safeAreaInset(edge: .bottom) {
            if let rest = timer.rest {
                // Keyed on the rest's start so each rest gets a fresh bar, and its own "done" haptic.
                RestTimerBar(rest: rest.endsAt, total: rest.seconds, exerciseName: rest.exerciseName,
                             onAddTime: { timer.addTime() },
                             onSkip: { timer.skip() },
                             onFinished: { restsFinished += 1 })
                .id(rest.startedAt)
            }
        }
        .sensoryFeedback(.success, trigger: restsFinished)
        .sensoryFeedback(.success, trigger: repeatedSets)
        .animation(.snappy, value: timer.rest)
        .sheet(isPresented: $showAddExercise) {
            SessionExercisePicker(session: session, replacing: nil, metric: metric)
        }
        .sheet(item: $showingGuide) { ExerciseGuideSheet(exercise: $0) }
        .sheet(isPresented: Binding(get: { !missedLifts.isEmpty }, set: { if !$0 { missedLifts = [] } }),
               onDismiss: { showingSummary = true }) {
            MissReasonsSheet(session: session, missed: missedLifts)
        }
        .sheet(isPresented: $showingSummary, onDismiss: { dismiss() }) {
            WorkoutSummaryView(session: session)
        }
        .sheet(item: $swapping) { old in
            SessionExercisePicker(session: session, replacing: old, metric: metric)
        }
    }

    private var allLogged: Bool {
        !session.sets.isEmpty && session.loggedSetCount == session.sets.count
    }

    /// How far through the workout: working sets done of planned, and time since it started.
    private var progressStrip: some View {
        let working = session.sets.filter { !$0.isWarmup }
        let done = working.filter { $0.completedAt != nil }.count
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(done) of \(Units.count(working.count, "set"))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Spacer()
                TimelineView(.periodic(from: session.date, by: 60)) { context in
                    let minutes = max(0, Int(context.date.timeIntervalSince(session.date) / 60))
                    // Not for a workout picked back up the next day, where the clock means nothing.
                    if minutes < 12 * 60 {
                        Label(minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min", systemImage: "clock")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            ProgressView(value: Double(done), total: Double(max(working.count, 1)))
                .tint(done == working.count && done > 0 ? .green : .accentColor)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .animation(.snappy, value: done)
    }

    /// The lift's name (opens its guide), its target, how many working sets are done, and its menu.
    private func exerciseHeader(_ exercise: Exercise, sets: [SetEntry]) -> some View {
        let working = sets.filter { !$0.isWarmup }
        let done = working.filter { $0.completedAt != nil }.count
        let finished = !working.isEmpty && done == working.count
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            // The name opens the guide as a sheet; the rest keeps running underneath, since the
            // timer is shared and not owned by this screen.
            Button { showingGuide = exercise } label: {
                VStack(alignment: .leading, spacing: 2) {
                    if let label = session.supersetLabels[exercise.id] {
                        Label("Superset \(label)", systemImage: "link")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    HStack(spacing: 5) {
                        // Color.primary, not .primary: a section header's grey would win over the hierarchical style.
                        Text(exercise.name).font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                        Image(systemName: "info.circle").imageScale(.small).foregroundStyle(.secondary)
                    }
                    Text("\(exercise.repRangeLow)–\(exercise.repRangeHigh) reps · RPE \(Units.number(exercise.rpeCap)) or below · rest \(RestRule.label(exercise.restSeconds))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(exercise.name), how to do it")
            Spacer(minLength: 4)
            // Not at the accessibility sizes, where it squeezes the name into a column; the strip
            // at the top still says how far through the workout is.
            if !working.isEmpty, !dynamicTypeSize.isAccessibilitySize {
                Label("\(done)/\(working.count)", systemImage: finished ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(finished ? Color.green : Color.secondary)
                    .accessibilityLabel("\(done) of \(working.count) sets done")
            }
            exerciseMenu(exercise, hasLoggedSets: sets.contains { $0.reps > 0 })
        }
        .textCase(nil)
        .padding(.bottom, 2)
    }

    /// Swap or skip for today only: the program is not edited, and a skipped lift leaves no
    /// sets behind, so it gets no verdict and cannot count as a miss.
    private func exerciseMenu(_ exercise: Exercise, hasLoggedSets: Bool) -> some View {
        Menu {
            Button("How to do it", systemImage: "info.circle") { showingGuide = exercise }
            Button("Swap exercise", systemImage: "arrow.left.arrow.right") { swapping = exercise }
            supersetMenu(exercise)
            Button(hasLoggedSets ? "Skip remaining sets" : "Skip exercise", systemImage: "forward.end", role: .destructive) {
                session.skip(exercise, in: context)
                context.saveOrLog()
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.body)
        }
        .textCase(nil)
        .accessibilityLabel("\(exercise.name) options")
    }

    /// Joins a lift to the next one for today, or takes it out of its superset.
    @ViewBuilder private func supersetMenu(_ exercise: Exercise) -> some View {
        let order = session.orderedExercises
        let group = session.supersetGroup(of: exercise)
        if group.count > 1 {
            Button("Remove from superset", systemImage: "xmark.circle") {
                session.removeFromSuperset(exercise)
                context.saveOrLog()
            }
        }
        if let index = order.firstIndex(where: { $0.persistentModelID == exercise.persistentModelID }),
           index + 1 < order.count, !session.supersetLinks.contains(exercise.id) {
            Button("Superset with \(order[index + 1].name)", systemImage: "link") {
                session.toggleSupersetWithNext(exercise)
                context.saveOrLog()
            }
        }
    }

    /// Under the first lift of a superset: how to run it.
    private func supersetNote(_ exercise: Exercise) -> String? {
        let group = session.supersetGroup(of: exercise)
        guard group.count > 1, group.first?.persistentModelID == exercise.persistentModelID else { return nil }
        let rest = Superset.restSeconds(group.map { RestRule.clamp($0.restSeconds) })
        return "Superset: one set of each of \(group.map(\.name).formatted(.list(type: .and))), then rest \(RestRule.label(rest)). Ticking a set before the last one goes straight on."
    }

    /// Last session's sets, in the app's one set format, over the column names.
    private func tableHeader(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let last = exercise.sessionResults().last {
                let sets = Units.sets(last.sets, metric: metric)
                if !sets.isEmpty {
                    Label {
                        Text("Last time: \(sets)")
                    } icon: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            plateLine(exercise)
            SetColumnsHeader(unit: metric ? "kg" : "lb")
        }
        .listRowSeparator(.hidden, edges: .bottom)
    }

    /// What goes on each side of the bar for the next set to do, on barbell lifts only: the
    /// library's guide names the equipment, and a custom exercise has no guide to go by.
    @ViewBuilder private func plateLine(_ exercise: Exercise) -> some View {
        let sets = session.sets(for: exercise).filter { !$0.isWarmup && $0.weight > 0 }
        if ExerciseGuides.guide(for: exercise.librarySpecName ?? exercise.name)?.implement == .barbell,
           let settings = settingsList.first,
           let next = sets.first(where: { $0.completedAt == nil }) ?? sets.last {
            let unit = metric ? "kg" : "lb"
            let total = Units.display(next.weight, metric: metric)
            if let loading = PlateMath.loading(total: total, bar: PlateMath.barWeight(metric: metric), plates: settings.ownedPlates) {
                Label {
                    if loading.shortBy > 0 {
                        Text("\(Units.number(total)) \(unit): \(PlateMath.describe(loading)) each side makes \(Units.number(loading.total)), \(Units.number(loading.shortBy, maxFraction: 2)) \(unit) short with your plates")
                    } else if loading.perSide.isEmpty {
                        Text("\(Units.number(total)) \(unit): empty bar")
                    } else {
                        Text("\(Units.number(total)) \(unit): \(PlateMath.describe(loading)) each side")
                    }
                } icon: {
                    Image(systemName: "circle.circle")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(loading.shortBy > 0 ? Color.orange : Color.secondary)
            }
        }
    }

    /// The rest after a set. In a superset only the round's last lift rests, for the longest of
    /// the round's rests; the others go straight on to the next lift.
    private func startRest(after exercise: Exercise) {
        let group = session.supersetGroup(of: exercise)
        guard group.last?.persistentModelID == exercise.persistentModelID else {
            // On to the next lift of the round: a rest still running from before is over.
            if timer.rest != nil { timer.skip() }
            return
        }
        let seconds = Superset.restSeconds(group.map { RestRule.clamp($0.restSeconds) })
        timer.start(seconds: seconds, exerciseName: group.count > 1 ? group.map(\.name).joined(separator: " + ") : exercise.name,
                    dayName: session.templateDayName)
    }

    /// Finishes at once when every set has reps; otherwise asks, since finishing drops the rest.
    /// Logged working sets with no RPE. The engine counts a missing RPE as 10, so these cannot
    /// earn a Progressed verdict (DESIGN.md §2.2: RPE is required on working sets).
    private var setsMissingRPE: Int {
        session.sets.filter { !$0.isWarmup && $0.reps > 0 && $0.rpe == nil }.count
    }

    private func requestFinish() {
        let logged = session.loggedSetCount
        if logged == 0 {
            confirmDiscard = true
        } else if setsMissingRPE > 0 {
            confirmMissingRPE = true
        } else if logged < session.sets.count {
            confirmPartialFinish = true
        } else {
            finish()
        }
    }

    private func finish() {
        timer.finishWorkout()
        // Counted before the deletes: until the save, `session.sets` still lists the deleted sets,
        // so checking it afterwards kept a discarded workout as an empty completed session.
        let hasLoggedSets = session.loggedSetCount > 0
        for set in session.sets where set.reps <= 0 {
            context.delete(set)
        }
        session.isCompleted = hasLoggedSets
        if !hasLoggedSets { context.delete(session) }
        context.saveOrLog()
        if hasLoggedSets, settingsList.first?.saveWorkoutsToHealthEnabled == true {
            let session = session
            Task {
                guard let id = await HealthService.saveWorkout(session) else { return }
                session.healthWorkoutID = id
                context.saveOrLog()
            }
        }
        // A missed lift gets asked about before the screen goes; the sheet dismisses it.
        let missed = hasLoggedSets ? session.orderedExercises.filter { exercise in
            let sets = session.sets(for: exercise).filter { $0.reps > 0 }
            return ProgressionEngine.verdict(for: sets.map(\.logged),
                                             config: exercise.config) == .failed
        } : []
        // A discarded workout just goes; a finished one gets its summary once any misses are explained.
        if !hasLoggedSets {
            dismiss()
        } else if missed.isEmpty {
            showingSummary = true
        } else {
            missedLifts = missed
        }
    }
}

/// Adds an exercise that was not planned, or with `replacing` set, swaps it in for that
/// exercise. Either way it gets the weight the engine would have prescribed.
private struct SessionExercisePicker: View {
    var session: WorkoutSession
    var replacing: Exercise?
    var metric: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(filter: #Predicate<WorkoutSession> { $0.isCompleted }) private var completedSessions: [WorkoutSession]
    @State private var query = ""

    private var candidates: [Exercise] {
        let inSession = Set(session.orderedExercises.map(\.id))
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return exercises.filter { !inSession.contains($0.id) && (q.isEmpty || $0.name.lowercased().contains(q)
            || $0.muscles.contains { $0.muscle.displayName.lowercased().contains(q) }) }
    }

    /// When swapping, exercises that train the same main muscle come first.
    private var similar: [Exercise] {
        guard let muscle = replacing?.primaryMuscle else { return [] }
        return candidates.filter { $0.primaryMuscle == muscle }
    }

    var body: some View {
        NavigationStack {
            List {
                if !similar.isEmpty, let muscle = replacing?.primaryMuscle {
                    Section("Same muscle: \(muscle.displayName)") { rows(similar) }
                    Section("Everything else") { rows(candidates.filter { !similar.contains($0) }) }
                } else {
                    rows(candidates)
                }
            }
            .searchable(text: $query, prompt: "Search by name or muscle")
            .navigationTitle(replacing.map { "Swap \($0.name)" } ?? "Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func rows(_ list: [Exercise]) -> some View {
        ForEach(list, id: \.persistentModelID) { exercise in
            Button { choose(exercise) } label: { ExerciseSummaryRow(exercise: exercise, metric: metric) }
                .foregroundStyle(.primary)
        }
    }

    /// The same inputs the Today plan used, so a swapped-in lift is 5% lighter on a low day and
    /// a stalled one gets the volume check before a deload.
    private func choose(_ exercise: Exercise) {
        let readiness = session.readiness
        let volume = PlanService.averageWeeklyVolume(completedSessions: completedSessions)
        let prescription = PlanService.prescription(for: exercise, readiness: readiness.hasAnyInput ? readiness : nil,
                                                    weeklyVolume: volume, metric: metric)
        if let replacing {
            session.swap(replacing, for: exercise, weight: prescription.weight, in: context)
        } else {
            session.addExercise(exercise, weight: prescription.weight, in: context)
        }
        context.saveOrLog()
        dismiss()
    }
}

/// Counts down the rest, then says so once and offers to carry on.
private struct RestTimerBar: View {
    var rest: Date
    var total: Int
    var exerciseName: String
    var onAddTime: () -> Void
    var onSkip: () -> Void
    var onFinished: () -> Void

    @State private var reportedFinished = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let remaining = Int(rest.timeIntervalSince(timeline.date).rounded(.up))
            let done = remaining <= 0
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(done ? "Rest done" : "Rest \(RestRule.label(remaining))")
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(done ? "Next set of \(exerciseName)." : "After \(exerciseName)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !done {
                    Button("+30 s", action: onAddTime)
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Add thirty seconds of rest")
                }
                Button(done ? "Go" : "Skip", action: onSkip)
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(done ? "Dismiss rest timer" : "Skip the rest of the timer")
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.bar)
            .overlay(alignment: .top) {
                ProgressView(value: Double(max(0, min(total, remaining))), total: Double(max(total, 1)))
                    .progressViewStyle(.linear)
                    .tint(done ? .green : .accentColor)
            }
            .onChange(of: done) { _, isDone in
                if isDone, !reportedFinished {
                    reportedFinished = true
                    onFinished()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(done ? "Rest done" : "Rest, \(RestRule.label(remaining)) left")
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
