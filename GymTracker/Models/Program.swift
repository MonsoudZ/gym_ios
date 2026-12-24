import Foundation
import SwiftData

/// A training program you own: an ordered list of days, each an ordered list of exercises.
/// The built-in splits are seeded as Programs so they can be edited like any other.
@Model
final class Program {
    var id: UUID
    var name: String
    /// Who the program is for and how to run it. Set from a built-in's summary when seeded;
    /// empty for a program the lifter made.
    var summary: String = ""
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \ProgramDay.program) var days: [ProgramDay] = []

    init(name: String) {
        id = UUID()
        self.name = name
        createdAt = .now
    }

    var orderedDays: [ProgramDay] { days.sorted { $0.order < $1.order } }

    @discardableResult
    func addDay(named name: String) -> ProgramDay {
        let day = ProgramDay(name: name, order: (days.map(\.order).max() ?? -1) + 1)
        day.program = self
        days.append(day)
        return day
    }

    func renumberDays() {
        for (index, day) in orderedDays.enumerated() { day.order = index }
    }

    /// Turns a built-in split into a program. Names are resolved against `exercises` here and
    /// nowhere else: a library lift the lifter renamed still answers to its library name, then
    /// any exercise by its current name. A name with no matching exercise is dropped.
    static func make(from builtIn: BuiltInProgram, exercises: [Exercise]) -> Program {
        let program = Program(name: builtIn.name)
        program.summary = builtIn.summary
        let ids = ExerciseIDs(exercises)
        for (index, day) in builtIn.days.enumerated() {
            let model = ProgramDay(name: day.name, order: index, exerciseIDs: [])
            model.apply(day, ids: ids)
            model.program = program
            program.days.append(model)
        }
        return program
    }

    /// Whether this program is still `builtIn`: same name, same days in order with the same
    /// exercises (by library name). `exactly` also holds supersets and each day's set counts to
    /// it, so that nothing the lifter changed is overwritten by an update.
    func isUnedited(_ builtIn: BuiltInProgram, exercises: [Exercise], exactly: Bool = true) -> Bool {
        let days = orderedDays
        guard name == builtIn.name, days.count == builtIn.days.count else { return false }
        return zip(days, builtIn.days).allSatisfy { day, original in
            let dayExercises = day.exercises(from: exercises)
            let byName = Dictionary(dayExercises.map { ($0.librarySpecName ?? $0.name, $0) }, uniquingKeysWith: { first, _ in first })
            guard day.name == original.name, dayExercises.map({ $0.librarySpecName ?? $0.name }) == original.exerciseNames else { return false }
            guard exactly else { return true }
            let supersets = Set(dayExercises.filter { day.supersetLinks.contains($0.id) }.map { $0.librarySpecName ?? $0.name })
            return supersets == Set(original.supersetWithNext)
                && original.exerciseNames.allSatisfy { name in
                    guard let exercise = byName[name] else { return false }
                    return day.setCountsByExerciseID[exercise.id.uuidString] == original.sets[name]
                }
        }
    }

    /// Rewrites this program's days to `builtIn` in place, keeping each `ProgramDay` (so its id,
    /// and with it the rotation, survive). Only for a program `isUnedited` against an older
    /// version with the same day names; the summary follows unless the lifter wrote their own.
    func update(to builtIn: BuiltInProgram, from previous: BuiltInProgram, exercises: [Exercise]) {
        let days = orderedDays
        guard days.map(\.name) == builtIn.days.map(\.name) else { return }
        let ids = ExerciseIDs(exercises)
        for (day, newDay) in zip(days, builtIn.days) { day.apply(newDay, ids: ids) }
        if summary.isEmpty || summary == previous.summary { summary = builtIn.summary }
    }
}

/// Library and display names to exercise ids, as built-in programs refer to exercises: by
/// library name first, so a renamed library exercise is still found.
private struct ExerciseIDs {
    private let byLibraryName: [String: UUID]
    private let byName: [String: UUID]

    init(_ exercises: [Exercise]) {
        byLibraryName = Dictionary(exercises.compactMap { exercise in exercise.librarySpecName.map { ($0, exercise.id) } },
                                   uniquingKeysWith: { first, _ in first })
        byName = Dictionary(exercises.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
    }

    subscript(name: String) -> UUID? { byLibraryName[name] ?? byName[name] }
}

extension ProgramDay {
    /// Sets this day's exercises, supersets and set counts from `day`.
    fileprivate func apply(_ day: BuiltInDay, ids: ExerciseIDs) {
        exerciseIDs = day.exerciseNames.compactMap { ids[$0] }
        supersetLinks = day.supersetWithNext.compactMap { ids[$0] }
        setCountsByExerciseID = Dictionary(day.sets.compactMap { name, sets in ids[name].map { ($0.uuidString, sets) } },
                                           uniquingKeysWith: { first, _ in first })
    }
}

@Model
final class ProgramDay {
    var id: UUID
    var name: String
    var order: Int
    /// Exercises in order, by `Exercise.id`, so renaming an exercise leaves the day intact.
    var exerciseIDs: [UUID] = []
    /// Exercise names from installs that predate `exerciseIDs`. `Seeder.migrate` turns these
    /// into ids on launch; nothing else reads them.
    @Attribute(originalName: "exerciseNames") var legacyExerciseNames: [String] = []
    /// Exercises done as a superset with the one after them (DESIGN.md §2.7), by `Exercise.id`.
    /// A workout started from the day starts with these.
    var supersetLinks: [UUID] = []
    /// Sets on this day where they differ from the exercise's own count, by `Exercise.id`, so a
    /// lift can be 4 sets here and 3 elsewhere. A day without an entry uses the exercise's.
    var setCountsByExerciseID: [String: Int] = [:]
    var program: Program?

    init(name: String, order: Int, exerciseIDs: [UUID] = []) {
        id = UUID()
        self.name = name
        self.order = order
        self.exerciseIDs = exerciseIDs
    }

    /// The sets `exercise` gets on this day.
    func setCount(for exercise: Exercise) -> Int {
        setCountsByExerciseID[exercise.id.uuidString] ?? exercise.setCount
    }

    /// Sets `exercise` to `sets` on this day; the exercise's own count clears the entry.
    func setSetCount(_ sets: Int, for exercise: Exercise) {
        setCountsByExerciseID[exercise.id.uuidString] = sets == exercise.setCount ? nil : sets
    }

    /// "A1", "A2"… for the day's exercises that are in a superset.
    var supersetLabels: [UUID: String] {
        Superset.labels(order: exerciseIDs, links: Set(supersetLinks))
    }

    /// Takes the exercises at `offsets` out of their supersets, before they move or go.
    func unlinkSupersets(at offsets: IndexSet) {
        for index in offsets where exerciseIDs.indices.contains(index) {
            supersetLinks = Superset.removing(exerciseIDs[index], order: exerciseIDs, links: supersetLinks)
        }
    }

    /// The day's exercises in order, skipping any id that no longer resolves.
    func exercises(from all: [Exercise]) -> [Exercise] {
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return exerciseIDs.compactMap { byID[$0] }
    }
}

// MARK: - Analysis (DESIGN.md §2.6)

extension ProgramDay {
    /// The day as the analysis reads it, from the exercises as they stand now.
    func planned(from all: [Exercise]) -> PlannedDay {
        let lifts = exercises(from: all).map {
            PlannedLift(id: $0.id, muscles: $0.muscles, setCount: setCount(for: $0), restSeconds: $0.restSeconds)
        }
        return PlannedDay(name: name, lifts: lifts, supersetLinks: Set(supersetLinks))
    }
}

extension Program {
    func planned(from all: [Exercise]) -> [PlannedDay] { orderedDays.map { $0.planned(from: all) } }

    /// Weekly sets, frequency and session length as the program stands. `sessionsPerWeek` nil
    /// is one session per day.
    func analysis(exercises: [Exercise], sessionsPerWeek: Int? = nil) -> ProgramAnalysis.Result {
        ProgramAnalysis.analyze(planned(from: exercises), sessionsPerWeek: sessionsPerWeek)
    }

    /// Whether it still has its built-in's days and exercises in order, so the written summary
    /// still describes it. Set counts and rests may differ: the live numbers show those.
    func matchesBuiltIn(exercises: [Exercise]) -> Bool {
        guard let builtIn = BuiltInPrograms.named(name) else { return false }
        return isUnedited(builtIn, exercises: exercises, exactly: false)
    }
}

extension UserSettings {
    /// The sessions a week a program's numbers are counted at: the lifter's own target, or
    /// nil for one per program day.
    var analysisSessionsPerWeek: Int? { weeklySessionTarget > 0 ? weeklySessionTarget : nil }
}
