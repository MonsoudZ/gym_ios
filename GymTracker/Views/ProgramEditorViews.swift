import SwiftUI
import SwiftData

// MARK: - All programs

struct ProgramsListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var newName = ""
    @State private var showNew = false
    @State private var programToDelete: Program?

    private var settings: UserSettings? { settingsList.first }

    var body: some View {
        List {
            ForEach(programs, id: \.persistentModelID) { program in
                NavigationLink(value: program) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(program.name)
                            // Worked out from the program as it is, so an edit shows here at once.
                            Text(ProgramAnalysis.headline(program.analysis(exercises: exercises,
                                                                             sessionsPerWeek: settings?.analysisSessionsPerWeek)))
                                .font(.caption).foregroundStyle(.secondary)
                            if !program.summary.isEmpty, program.matchesBuiltIn(exercises: exercises) {
                                Text(program.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        Spacer()
                        if settings?.activeProgram(in: programs)?.id == program.id {
                            Text("Active").font(.caption).foregroundStyle(.tint)
                        }
                    }
                }
            }
            .onDelete { offsets in programToDelete = offsets.first.map { programs[$0] } }
            Section {
                Button("New program", systemImage: "plus") { newName = ""; showNew = true }
            } footer: {
                Text("A new program starts empty. Or open a built-in one and change it.")
            }
        }
        .navigationTitle("Programs")
        // The destination for Program is declared once, on the Settings stack root. Declaring it
        // here as well made SwiftUI push the editor and pop it straight back.
        .alert("New program", isPresented: $showNew) {
            TextField("Name", text: $newName)
            Button("Create") { create() }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(Text("Delete \(programToDelete?.name ?? "program")?"),
                            isPresented: Binding(isPresent: $programToDelete),
                            titleVisibility: .visible, presenting: programToDelete) { program in
            Button("Delete program and \(Units.count(program.days.count, "day"))", role: .destructive) { delete(program) }
            Button("Keep", role: .cancel) {}
        } message: { program in
            Text(settings?.activeProgram(in: programs)?.id == program.id
                 ? "This is your active program. Past workouts are kept; another program becomes active."
                 : "Past workouts are kept.")
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let program = Program(name: name)
        context.insert(program)
        settings?.activeProgramID = program.id
        context.saveOrLog()
    }

    private func delete(_ program: Program) {
        context.delete(program)
        if settings?.activeProgramID == program.id {
            settings?.activeProgramID = programs.first { $0.id != program.id }?.id
        }
        context.saveOrLog()
    }
}

// MARK: - One program: its days

struct ProgramEditorView: View {
    @Bindable var program: Program
    @Environment(\.modelContext) private var context
    @Query private var settingsList: [UserSettings]
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var newDayName = ""
    @State private var showNewDay = false
    /// Days swiped away, waiting on the confirmation: a day holds a list of exercises the lifter
    /// built, and a full swipe is easy to make by accident.
    @State private var daysToDelete: IndexSet?

    private var settings: UserSettings? { settingsList.first }
    private var isActive: Bool { settings?.activeProgram(in: programs)?.id == program.id }

    var body: some View {
        List {
            Section {
                TextField("Program name", text: $program.name)
                if isActive {
                    Label("Active program", systemImage: "checkmark.circle.fill").foregroundStyle(.tint)
                } else {
                    Button("Make this the active program") {
                        settings?.activeProgramID = program.id
                        context.saveOrLog()
                    }
                }
            } footer: {
                ProgramDescription(program: program, exercises: exercises)
            }
            ProgramAnalysisSection(program: program, exercises: exercises, settings: settings)
            Section {
                ForEach(program.orderedDays, id: \.persistentModelID) { day in
                    NavigationLink(value: day) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.name)
                            let names = day.exercises(from: exercises).map(\.name)
                            Text(names.isEmpty ? "No exercises yet" : names.joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            if !names.isEmpty {
                                let summary = ProgramAnalysis.summarize(day.planned(from: exercises))
                                Text("\(Units.count(summary.sets, "set")) · about \(summary.minutes) min")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { daysToDelete = $0 }
                .onMove(perform: moveDays)
                Button("Add day", systemImage: "plus") { newDayName = ""; showNewDay = true }
            } header: {
                Text("Days")
            } footer: {
                Text("Days run in this order and repeat. Drag to reorder.")
            }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        // `presenting:` hands the offsets to the button: by the time it runs, dismissing may
        // already have cleared `daysToDelete`.
        .confirmationDialog(deleteDaysTitle, isPresented: Binding(isPresent: $daysToDelete),
                            titleVisibility: .visible, presenting: daysToDelete) { offsets in
            Button("Delete", role: .destructive) { deleteDays(at: offsets) }
        } message: { _ in
            Text("The exercises stay in your library and past workouts are kept.")
        }
        .toolbar { EditButton() }
        .navigationDestination(for: ProgramDay.self) { DayEditorView(day: $0) }
        .alert("New day", isPresented: $showNewDay) {
            TextField("e.g. Upper body", text: $newDayName)
            Button("Add") {
                let name = newDayName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let day = program.addDay(named: name)
                context.insert(day)
                context.saveOrLog()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var deleteDaysTitle: String {
        let days = program.orderedDays
        let names = (daysToDelete ?? []).compactMap { days.indices.contains($0) ? days[$0].name : nil }
        return names.count == 1 ? "Delete \(names[0])?" : names.isEmpty ? "Delete day?" : "Delete \(names.count) days?"
    }

    private func deleteDays(at offsets: IndexSet) {
        let days = program.orderedDays
        for index in offsets where days.indices.contains(index) { context.delete(days[index]) }
        program.renumberDays()
        context.saveOrLog()
    }

    private func moveDays(from source: IndexSet, to destination: Int) {
        var days = program.orderedDays
        days.move(fromOffsets: source, toOffset: destination)
        for (index, day) in days.enumerated() { day.order = index }
        context.saveOrLog()
    }
}

// MARK: - One day: its exercises

struct DayEditorView: View {
    @Bindable var day: ProgramDay
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query private var settingsList: [UserSettings]

    private var metric: Bool { settingsList.first?.usesMetric ?? false }

    var body: some View {
        List {
            Section {
                TextField("Day name", text: $day.name)
            }
            Section {
                let labels = day.supersetLabels
                ForEach(Array(day.exerciseIDs.enumerated()), id: \.element) { index, exerciseID in
                    Group {
                        if let exercise = exercises.first(where: { $0.id == exerciseID }) {
                            NavigationLink(value: exercise) {
                                VStack(alignment: .leading, spacing: 2) {
                                    if let label = labels[exerciseID] {
                                        Label("Superset \(label)", systemImage: "link")
                                            .font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                                    }
                                    ExerciseSummaryRow(exercise: exercise, metric: metric, setCount: day.setCount(for: exercise))
                                }
                            }
                            .contextMenu {
                                Picker("Sets on this day", selection: Binding(get: { day.setCount(for: exercise) }, set: {
                                    day.setSetCount($0, for: exercise)
                                    context.saveOrLog()
                                })) {
                                    ForEach(1...8, id: \.self) { Text(Units.count($0, "set")).tag($0) }
                                }
                                .pickerStyle(.menu)
                                if day.setCount(for: exercise) != exercise.setCount {
                                    Button("Use its usual \(Units.count(exercise.setCount, "set"))") {
                                        day.setSetCount(exercise.setCount, for: exercise)
                                        context.saveOrLog()
                                    }
                                }
                            }
                        } else {
                            Text("Missing exercise").foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if index + 1 < day.exerciseIDs.count {
                            let linked = day.supersetLinks.contains(exerciseID)
                            Button(linked ? "Unlink" : "Superset", systemImage: linked ? "xmark.circle" : "link") {
                                day.supersetLinks = Superset.toggledLink(exerciseID, in: day.supersetLinks)
                                context.saveOrLog()
                            }
                            .tint(.accentColor)
                        }
                    }
                }
                .onDelete { offsets in
                    day.unlinkSupersets(at: offsets)
                    for index in offsets where day.exerciseIDs.indices.contains(index) {
                        day.setCountsByExerciseID[day.exerciseIDs[index].uuidString] = nil
                    }
                    day.exerciseIDs.remove(atOffsets: offsets)
                    context.saveOrLog()
                }
                .onMove { source, destination in
                    // A moved lift leaves its superset, rather than pairing with its new neighbour.
                    day.unlinkSupersets(at: source)
                    day.exerciseIDs.move(fromOffsets: source, toOffset: destination)
                    context.saveOrLog()
                }
                NavigationLink {
                    ExercisePickerView(day: day)
                } label: {
                    Label("Add exercises", systemImage: "plus")
                }
            } header: {
                let summary = ProgramAnalysis.summarize(day.planned(from: exercises))
                Text(summary.lifts == 0 ? "Exercises" : "Exercises · \(Units.count(summary.sets, "set")) · about \(summary.minutes) min")
            } footer: {
                Text("Tap an exercise to change its sets, rep range, or plate step. Those settings follow the exercise everywhere it appears. Swipe right to superset it with the next one: one set of each, then the rest. Press and hold to give it a different number of sets on this day only.")
            }
        }
        .navigationTitle(day.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .navigationDestination(for: Exercise.self) { ExerciseDetailView(exercise: $0) }
    }
}

struct ExerciseSummaryRow: View {
    var exercise: Exercise
    var metric: Bool
    /// The day's own set count, where a program day sets one.
    var setCount: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
            Text("\(setCount ?? exercise.setCount) × \(exercise.repRangeLow)–\(exercise.repRangeHigh) · +\(Units.weight(exercise.increment, metric: metric))\(musclesText)")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private var musclesText: String {
        let primary = exercise.muscles.filter { $0.weight >= 1 }.map(\.muscle.displayName)
        return primary.isEmpty ? "" : " · \(primary.joined(separator: ", "))"
    }
}

// MARK: - Pick exercises (library or new)
