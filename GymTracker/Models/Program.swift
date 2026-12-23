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
        let idsByLibraryName = Dictionary(exercises.compactMap { exercise in exercise.librarySpecName.map { ($0, exercise.id) } },
                                          uniquingKeysWith: { first, _ in first })
        let idsByName = Dictionary(exercises.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
        let program = Program(name: builtIn.name)
        program.summary = builtIn.summary
        for (index, day) in builtIn.days.enumerated() {
            let ids = day.exerciseNames.compactMap { idsByLibraryName[$0] ?? idsByName[$0] }
            let model = ProgramDay(name: day.name, order: index, exerciseIDs: ids)
            model.supersetLinks = day.supersetWithNext.compactMap { idsByLibraryName[$0] ?? idsByName[$0] }
            model.program = program
            program.days.append(model)
        }
        return program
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
    var program: Program?

    init(name: String, order: Int, exerciseIDs: [UUID] = []) {
        id = UUID()
        self.name = name
        self.order = order
        self.exerciseIDs = exerciseIDs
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
            PlannedLift(id: $0.id, muscles: $0.muscles, setCount: $0.setCount, restSeconds: $0.restSeconds)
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
        let days = orderedDays
        guard days.count == builtIn.days.count else { return false }
        return zip(days, builtIn.days).allSatisfy { day, original in
            day.name == original.name
                && day.exercises(from: exercises).map { $0.librarySpecName ?? $0.name } == original.exerciseNames
        }
    }
}

extension UserSettings {
    /// The sessions a week a program's numbers are counted at: the lifter's own target, or
    /// nil for one per program day.
    var analysisSessionsPerWeek: Int? { weeklySessionTarget > 0 ? weeklySessionTarget : nil }
}
