import Foundation
import SwiftData

/// Reads the store into a `SetupSnapshot` for the export, and writes one back for Settings →
/// Data → Restore programs, goals and settings.
enum SetupBackup {
    static func snapshot(context: ModelContext, now: Date = .now) throws -> SetupSnapshot? {
        guard let settings = try context.fetch(FetchDescriptor<UserSettings>()).first else { return nil }
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let programs = try context.fetch(FetchDescriptor<Program>(sortBy: [SortDescriptor(\.createdAt)]))
        return SetupSnapshot(
            version: SetupSnapshot.currentVersion,
            exportedAt: now,
            exercises: exercises.map { exercise in
                SetupSnapshot.ExerciseSetup(
                    name: exercise.name, librarySpecName: exercise.librarySpecName, notes: exercise.notes,
                    muscles: exercise.muscles, repRangeLow: exercise.repRangeLow, repRangeHigh: exercise.repRangeHigh,
                    increment: exercise.increment, setCount: exercise.setCount, rpeCap: exercise.rpeCap,
                    startingWeight: exercise.startingWeight, restSeconds: exercise.restSeconds,
                    goalWeightKg: exercise.goalWeightKg, goalReps: exercise.goalReps)
            },
            programs: programs.map { program in
                SetupSnapshot.ProgramSetup(name: program.name, days: program.orderedDays.map { day in
                    SetupSnapshot.DaySetup(name: day.name, exercises: day.exercises(from: exercises).map(\.name),
                                           supersetWithNext: day.supersetLinks.isEmpty ? nil
                                               : day.exercises(from: exercises).filter { day.supersetLinks.contains($0.id) }.map(\.name),
                                           sets: day.setCountsByExerciseID.isEmpty ? nil
                                               : Dictionary(day.exercises(from: exercises).compactMap { exercise in
                                                   day.setCountsByExerciseID[exercise.id.uuidString].map { (exercise.name, $0) }
                                               }, uniquingKeysWith: { first, _ in first }))
                })
            },
            activeProgram: settings.activeProgram(in: programs)?.name,
            settings: SetupSnapshot.SettingsSetup(
                usesMetric: settings.usesMetric, repStyle: settings.repStyleRaw, goal: settings.goal.rawValue,
                goalRatePercentPerWeek: settings.goalRatePercentPerWeek, proteinPerKgOverride: settings.proteinPerKgOverride,
                fatFloorPerKg: settings.fatFloorPerKg, heightCm: settings.heightCm, ageYears: settings.ageYears,
                isMale: settings.isMale, activityFactor: settings.activityFactor, assumedWeightKg: settings.assumedWeightKg,
                cumulativeAdjustmentKcal: settings.cumulativeAdjustmentKcal, lastAdjustmentDate: settings.lastAdjustmentDate,
                weeklySessionTarget: settings.weeklySessionTarget, autoBackupEnabled: settings.autoBackupEnabled,
                missingPoundPlates: settings.missingPoundPlatesRaw, missingKilogramPlates: settings.missingKilogramPlatesRaw,
                heldTargetKcal: settings.heldTargetKcal))
    }

    static func plan(_ snapshot: SetupSnapshot, context: ModelContext) -> SetupRestorePlan {
        let exercises = context.all(Exercise.self)
        let programs = context.all(Program.self)
        return SetupRestorePlan.make(snapshot,
                                     existing: exercises.map { ExistingExercise(name: $0.name, librarySpecName: $0.librarySpecName) },
                                     existingPrograms: Set(programs.map(\.name)))
    }

    /// Writes the snapshot over what is here, as `plan` describes. History is not touched: sets
    /// stay with their exercise, whose settings change around them.
    static func restore(_ snapshot: SetupSnapshot, context: ModelContext) {
        let plan = plan(snapshot, context: context)
        var exercises = context.all(Exercise.self)
        let metric = snapshot.settings.usesMetric

        // Renames first, so that no restored name is held by another row when it is written.
        for (from, to) in plan.renamed {
            exercises.first { $0.name == from }?.name = to
        }
        // Exercises the file does not name (made on this phone, or added to the library since)
        // follow the restored units and rep style as if the lifter had picked them; the file's
        // own exercises are then written with exactly the values it holds.
        if let settings = context.settings {
            if settings.usesMetric != metric {
                Seeder.applyUnits(metric: metric, context: context)
            }
            if let style = RepStyle(rawValue: snapshot.settings.repStyle), style != settings.repStyle {
                Seeder.applyRepStyle(from: settings.repStyle, to: style, context: context)
            }
        }
        for setup in snapshot.exercises {
            let exercise: Exercise
            if let existing = exercises.first(where: { $0.name == setup.name }) {
                exercise = existing
            } else {
                exercise = setup.librarySpecName.flatMap(ExerciseLibrary.spec).map { Exercise(spec: $0) }
                    ?? Exercise(name: setup.name, metric: metric)
                exercise.name = setup.name
                context.insert(exercise)
                exercises.append(exercise)
            }
            exercise.librarySpecName = setup.librarySpecName
            exercise.notes = setup.notes
            exercise.muscles = setup.muscles
            exercise.repRangeLow = setup.repRangeLow
            exercise.repRangeHigh = setup.repRangeHigh
            exercise.increment = setup.increment
            exercise.setCount = setup.setCount
            exercise.rpeCap = setup.rpeCap
            exercise.startingWeight = setup.startingWeight
            exercise.restSeconds = setup.restSeconds
            exercise.goalWeightKg = setup.goalWeightKg
            exercise.goalReps = setup.goalReps
        }

        let idsByName = Dictionary(exercises.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
        var programs = context.all(Program.self)
        for setup in snapshot.programs {
            let program: Program
            if let existing = programs.first(where: { $0.name == setup.name }) {
                program = existing
            } else {
                program = Program(name: setup.name)
                context.insert(program)
                programs.append(program)
            }
            // A day already here under the same name is kept and rewritten, so its id, which the
            // last workout points at to pick the next day, still resolves.
            var unused = program.orderedDays
            for (index, setupDay) in setup.days.enumerated() {
                let day: ProgramDay
                if let match = unused.firstIndex(where: { $0.name == setupDay.name }) {
                    day = unused.remove(at: match)
                } else {
                    day = ProgramDay(name: setupDay.name, order: index)
                    day.program = program
                    program.days.append(day)
                }
                day.order = index
                day.exerciseIDs = setupDay.exercises.compactMap { idsByName[$0] }
                day.supersetLinks = (setupDay.supersetWithNext ?? []).compactMap { idsByName[$0] }
                day.setCountsByExerciseID = Dictionary((setupDay.sets ?? [:]).compactMap { name, sets in
                    idsByName[name].map { ($0.uuidString, sets) }
                }, uniquingKeysWith: { first, _ in first })
            }
            for day in unused {
                program.days.removeAll { $0 === day }
                context.delete(day)
            }
        }

        if let settings = context.settings {
            let s = snapshot.settings
            settings.usesMetric = s.usesMetric
            settings.repStyleRaw = RepStyle(rawValue: s.repStyle)?.rawValue ?? settings.repStyleRaw
            settings.goal = Goal(rawValue: s.goal) ?? settings.goal
            settings.goalRatePercentPerWeek = s.goalRatePercentPerWeek
            settings.proteinPerKgOverride = s.proteinPerKgOverride
            settings.fatFloorPerKg = s.fatFloorPerKg
            settings.heightCm = s.heightCm
            settings.ageYears = s.ageYears
            settings.isMale = s.isMale
            settings.activityFactor = s.activityFactor
            settings.assumedWeightKg = s.assumedWeightKg
            settings.cumulativeAdjustmentKcal = s.cumulativeAdjustmentKcal
            settings.lastAdjustmentDate = s.lastAdjustmentDate
            settings.weeklySessionTarget = s.weeklySessionTarget
            settings.autoBackupEnabled = s.autoBackupEnabled
            if let plates = s.missingPoundPlates { settings.missingPoundPlatesRaw = plates }
            if let plates = s.missingKilogramPlates { settings.missingKilogramPlatesRaw = plates }
            settings.heldTargetKcal = s.heldTargetKcal
            settings.hasCompletedOnboarding = true
            if let name = snapshot.activeProgram, let active = programs.first(where: { $0.name == name }) {
                settings.activeProgramID = active.id
                settings.chosenDayID = nil
            }
        }
        context.saveOrLog()
    }
}
