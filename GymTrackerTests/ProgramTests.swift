import XCTest
import SwiftData
@testable import GymTracker

final class ProgramTests: XCTestCase {
    @MainActor
    private func program(days: [String]) -> Program {
        let program = Program(name: "T")
        for name in days { program.addDay(named: name) }
        return program
    }

    @MainActor
    func testNextDayRotatesAndWraps() {
        let program = program(days: ["Upper", "Lower"])
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [])?.name, "Upper")

        let upper = WorkoutSession(date: .now, templateDayName: "Upper")
        upper.isCompleted = true
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [upper])?.name, "Lower")

        let lower = WorkoutSession(date: .now.addingTimeInterval(60), templateDayName: "Lower")
        lower.isCompleted = true
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [upper, lower])?.name, "Upper")
    }

    @MainActor
    func testChosenDayOverridesRotationUntilItIsGone() {
        let program = program(days: ["Upper", "Lower"])
        let upper = WorkoutSession(date: .now, templateDayName: "Upper")
        upper.programDayID = program.orderedDays[0].id
        upper.isCompleted = true
        // Rotation says Lower; the lifter picks Upper again.
        XCTAssertEqual(PlanService.day(in: program, chosenID: nil, completedSessions: [upper])?.name, "Lower")
        XCTAssertEqual(PlanService.day(in: program, chosenID: program.orderedDays[0].id, completedSessions: [upper])?.name, "Upper")
        // A day that is no longer in the program falls back to the rotation.
        XCTAssertEqual(PlanService.day(in: program, chosenID: UUID(), completedSessions: [upper])?.name, "Lower")
        // After the out-of-order day is completed, the rotation carries on from it.
        let again = WorkoutSession(date: .now.addingTimeInterval(60), templateDayName: "Upper")
        again.programDayID = program.orderedDays[0].id
        again.isCompleted = true
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [upper, again])?.name, "Lower")
    }

    @MainActor
    func testNextDayIsNilForEmptyProgram() {
        XCTAssertNil(PlanService.nextDay(in: Program(name: "Empty"), completedSessions: []))
    }

    @MainActor
    func testRenamedDayFallsBackToFirst() {
        let program = program(days: ["A", "B"])
        let old = WorkoutSession(date: .now, templateDayName: "Gone")
        old.isCompleted = true
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [old])?.name, "A")
    }

    @MainActor
    func testRenamedDayStillRotatesWhenSessionRemembersItsID() {
        let program = program(days: ["A", "B"])
        let dayA = program.orderedDays[0]
        let session = WorkoutSession(date: .now, templateDayName: "A")
        session.programDayID = dayA.id
        session.isCompleted = true
        dayA.name = "Push"
        XCTAssertEqual(PlanService.nextDay(in: program, completedSessions: [session])?.name, "B")
    }

    @MainActor
    func testProgramFromBuiltInKeepsOrderAndLinksExercisesByID() {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        let program = Program.make(from: BuiltInPrograms.upperLower, exercises: exercises)
        XCTAssertEqual(program.orderedDays.map(\.name), ["Upper A", "Lower A", "Upper B", "Lower B"])
        let upperA = program.orderedDays[0]
        XCTAssertEqual(upperA.exercises(from: exercises).map(\.name).first, "Barbell Bench Press")
        XCTAssertEqual(upperA.exerciseIDs.count, BuiltInPrograms.upperLower.days[0].exerciseNames.count)
        XCTAssertTrue(upperA.legacyExerciseNames.isEmpty)
        let day = program.addDay(named: "Arms")
        XCTAssertEqual(day.order, 4)
    }

    @MainActor
    func testUnknownBuiltInExerciseNameIsDropped() {
        let bench = Exercise(spec: ExerciseLibrary.spec("Barbell Bench Press")!)
        let program = Program.make(from: BuiltInPrograms.upperLower, exercises: [bench])
        XCTAssertEqual(program.orderedDays[0].exerciseIDs, [bench.id])
        XCTAssertTrue(program.orderedDays[1].exerciseIDs.isEmpty)
    }

    @MainActor
    func testRenamingAnExerciseLeavesProgramsIntact() {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        let program = Program.make(from: BuiltInPrograms.pushPullLegs, exercises: exercises)
        let bench = exercises.first { $0.name == "Barbell Bench Press" }!
        bench.name = "Competition Bench"
        let push = program.orderedDays[0]
        XCTAssertEqual(push.exercises(from: exercises).first?.name, "Competition Bench")
        XCTAssertEqual(push.exercises(from: exercises).count, BuiltInPrograms.pushPullLegs.days[0].exerciseNames.count)
    }

    @MainActor
    func testCustomExerciseDefaultsToPoundStep() {
        let exercise = Exercise(name: "Landmine Press", metric: false)
        XCTAssertEqual(Units.lb(fromKg: exercise.increment), 5, accuracy: 0.0001)
        XCTAssertFalse(exercise.isFromLibrary)
        XCTAssertTrue(Exercise(spec: ExerciseLibrary.all[0]).isFromLibrary)
    }

    @MainActor
    func testEveryExerciseGetsItsOwnID() {
        let a = Exercise(name: "A", metric: true)
        let b = Exercise(name: "B", metric: true)
        XCTAssertNotEqual(a.id, b.id)
    }

    @MainActor
    func testBuiltInFromRenamedLibraryLiftStillFindsIt() {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        let bench = exercises.first { $0.name == "Barbell Bench Press" }!
        bench.name = "Bench"
        let program = Program.make(from: BuiltInPrograms.upperLower, exercises: exercises)
        XCTAssertEqual(program.orderedDays[0].exerciseIDs.first, bench.id)
        XCTAssertEqual(program.orderedDays[0].exerciseIDs.count, BuiltInPrograms.upperLower.days[0].exerciseNames.count)
        XCTAssertEqual(program.summary, BuiltInPrograms.upperLower.summary)
    }

    func testTheAnalysisFollowsEditsAndTheDescriptionSaysWhenItNoLongerFits() {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        let program = Program.make(from: BuiltInPrograms.upperLower, exercises: exercises)
        XCTAssertTrue(program.matchesBuiltIn(exercises: exercises))
        let before = program.analysis(exercises: exercises).weeklySets[.chest] ?? 0

        // One more set of bench on the day: chest goes up by one a week. Set counts don't make
        // the program differ from its description; the live numbers carry them.
        let bench = exercises.first { $0.name == "Barbell Bench Press" }!
        let benchDay = program.orderedDays.first { $0.exerciseIDs.contains(bench.id) }!
        benchDay.setSetCount(benchDay.setCount(for: bench) + 1, for: bench)
        XCTAssertEqual(program.analysis(exercises: exercises).weeklySets[.chest] ?? 0, before + 1, accuracy: 1e-9)
        XCTAssertTrue(program.matchesBuiltIn(exercises: exercises))
        XCTAssertFalse(program.isUnedited(BuiltInPrograms.upperLower, exercises: exercises), "but it is no longer exactly the built-in")

        // The day's count wins over the exercise's own; the exercise's applies where a day has none.
        let ownBefore = bench.setCount
        bench.setCount = 2
        XCTAssertEqual(benchDay.setCount(for: bench), BuiltInPrograms.upperLower.days[0].sets["Barbell Bench Press"]! + 1)
        bench.setCount = ownBefore
        let pushdown = exercises.first { $0.name == "Triceps Pushdown" }!
        XCTAssertEqual(benchDay.setCount(for: pushdown), pushdown.setCount)
        benchDay.setSetCount(pushdown.setCount, for: pushdown)
        XCTAssertNil(benchDay.setCountsByExerciseID[pushdown.id.uuidString], "the exercise's own count needs no entry")

        // Dropping an exercise does.
        program.orderedDays[0].exerciseIDs.removeLast()
        XCTAssertFalse(program.matchesBuiltIn(exercises: exercises))

        // At three workouts a week, the four days give three quarters of the sets.
        let four = program.analysis(exercises: exercises)
        let three = program.analysis(exercises: exercises, sessionsPerWeek: 3)
        XCTAssertEqual(three.weeklySets[.quads] ?? 0, (four.weeklySets[.quads] ?? 0) * 0.75, accuracy: 1e-9)
        XCTAssertFalse(Program(name: "Mine").matchesBuiltIn(exercises: exercises), "a program of the lifter's own has no original")
    }

    func testABuiltInsSupersetsComeThroughOnItsDays() throws {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        let builtIn = try XCTUnwrap(BuiltInPrograms.all.first { $0.days.contains { !$0.supersetWithNext.isEmpty } })
        let program = Program.make(from: builtIn, exercises: exercises)
        for (builtInDay, day) in zip(builtIn.days, program.orderedDays) {
            let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
            XCTAssertEqual(day.supersetLinks.compactMap { names[$0] }, builtInDay.supersetWithNext)
            for name in builtInDay.supersetWithNext {
                let id = try XCTUnwrap(exercises.first { $0.name == name }?.id)
                XCTAssertEqual(day.supersetLabels[id]?.hasSuffix("1"), true, "\(name) leads its superset")
            }
        }
    }
}

/// The built-in programs (DESIGN.md §2.6): well formed, one for every day count from 2 to 5, and
/// offered to older installs without bringing back one the lifter deleted.
final class BuiltInProgramTests: XCTestCase {
    /// Kept alive for the test's duration: a context whose container has been released traps.
    private var container: ModelContainer?

    @MainActor
    private func makeContext() throws -> ModelContext {
        let schema = AppSchema.schema
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        self.container = container
        return container.mainContext
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    private var newBuiltIns: [BuiltInProgram] {
        let originals = Set(BuiltInPrograms.originals.map(\.name))
        return BuiltInPrograms.all.filter { !originals.contains($0.name) }
    }

    func testEveryBuiltInIsWellFormed() {
        let names = BuiltInPrograms.all.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "program names are unique")
        XCTAssertEqual(BuiltInPrograms.all.first?.name, BuiltInPrograms.upperLower.name, "the default on a fresh install")
        for original in BuiltInPrograms.originals {
            XCTAssertNotNil(BuiltInPrograms.named(original.name), "\(original.name) is still shipped")
        }
        for program in BuiltInPrograms.all {
            XCTAssertFalse(program.summary.trimmingCharacters(in: .whitespaces).isEmpty, "\(program.name) has a summary")
            XCTAssertTrue((2...5).contains(program.days.count), "\(program.name) has \(program.days.count) days")
            let dayNames = program.days.map(\.name)
            XCTAssertEqual(Set(dayNames).count, dayNames.count, "\(program.name) day names are unique")
            for day in program.days {
                XCTAssertFalse(day.exerciseNames.isEmpty, "\(program.name) / \(day.name)")
                XCTAssertLessThanOrEqual(day.exerciseNames.count, 8, "\(program.name) / \(day.name) is too long a session")
                for (name, sets) in day.sets {
                    XCTAssertTrue(day.exerciseNames.contains(name), "\(program.name) / \(day.name) sets the count of \(name), which isn't on the day")
                    XCTAssertTrue((1...ProgramAnalysis.maxSuggestedSets).contains(sets), "\(program.name) / \(day.name): \(name) at \(sets) sets")
                }
                XCTAssertEqual(Set(day.exerciseNames).count, day.exerciseNames.count, "\(program.name) / \(day.name) repeats a lift")
                for name in day.exerciseNames {
                    XCTAssertNotNil(ExerciseLibrary.spec(name), "\(program.name) / \(day.name) names unknown exercise \(name)")
                }
                for name in day.supersetWithNext {
                    let index = day.exerciseNames.firstIndex(of: name)
                    XCTAssertNotNil(index, "\(program.name) / \(day.name) supersets \(name), which isn't on the day")
                    XCTAssertLess(index ?? .max, day.exerciseNames.count - 1, "\(program.name) / \(day.name): \(name) has nothing after it")
                }
            }
        }
    }

    func testThereIsAProgramForTwoToFiveDaysAWeek() {
        let dayCounts = Set(BuiltInPrograms.all.map(\.days.count))
        XCTAssertTrue(Set(2...5).isSubset(of: dayCounts), "day counts offered: \(dayCounts.sorted())")
    }

    /// One run through the days is a week. Every built-in, as the app's own analysis counts it on
    /// the seeded program, puts every major muscle at 10–20 weighted sets, no muscle over 20, and
    /// no session past 90 minutes; the editor has nothing to suggest for any of them.
    func testWeeklyVolumeStaysInTheBand() {
        let exercises = ExerciseLibrary.all.map { Exercise(spec: $0) }
        for builtIn in BuiltInPrograms.all {
            let program = Program.make(from: builtIn, exercises: exercises)
            let result = program.analysis(exercises: exercises)
            XCTAssertEqual(result.low.map(\.muscle), [], "\(builtIn.name) is under 10 sets a week")
            XCTAssertEqual(result.high.map(\.muscle), [], "\(builtIn.name) is over 20 sets a week")
            for muscle in ProgramAnalysis.majorMuscles {
                XCTAssertEqual(VolumeTracker.band(result.weeklySets[muscle] ?? 0), .ok, "\(builtIn.name): \(muscle.displayName)")
            }
            for day in result.days {
                XCTAssertLessThanOrEqual(day.minutes, 90, "\(builtIn.name) / \(day.name)")
            }
            XCTAssertEqual(ProgramAnalysis.suggestions(program.planned(from: exercises)).count, 0, builtIn.name)
        }
    }

    /// A built-in the lifter never touched follows the current version, in place: its days keep
    /// their ids, so the rotation carries on. An edited one, and a summary the lifter wrote, stay.
    @MainActor
    func testAnUneditedOlderBuiltInIsBroughtUpToDateAndAnEditedOneIsLeftAlone() throws {
        let context = try makeContext()
        Seeder.seedIfNeeded(context: context)
        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let old = PreviousBuiltInPrograms.December2026.self
        let upperLower = Program.make(from: old.upperLower, exercises: exercises)
        let fullBody = Program.make(from: old.fullBody, exercises: exercises)
        let pushPullLegs = Program.make(from: old.pushPullLegs, exercises: exercises)
        let arms = Program.make(from: BuiltInPrograms.upperLowerArmsShoulders, exercises: exercises)
        for program in [upperLower, fullBody, pushPullLegs, arms] { context.insert(program) }
        // Full Body loses an exercise; Push / Pull / Legs keeps its days but gets the lifter's own words.
        fullBody.orderedDays[0].exerciseIDs.removeLast()
        let editedFullBody = fullBody.orderedDays.map(\.exerciseIDs)
        pushPullLegs.summary = "My push day comes first."
        let dayIDs = upperLower.orderedDays.map(\.id)
        settings.activeProgramID = upperLower.id
        settings.offeredBuiltInProgramsRaw = Seeder.offeredRaw(Set(BuiltInPrograms.all.map(\.name)))
        context.saveOrLog()

        Seeder.ensurePrograms(context: context)

        XCTAssertEqual(upperLower.orderedDays.map(\.id), dayIDs, "the same days, so the rotation carries on")
        XCTAssertTrue(upperLower.isUnedited(BuiltInPrograms.upperLower, exercises: exercises), "exercises, supersets and set counts are the new version's")
        XCTAssertEqual(upperLower.summary, BuiltInPrograms.upperLower.summary)
        XCTAssertEqual(upperLower.analysis(exercises: exercises).low.count, 0)
        XCTAssertEqual(fullBody.orderedDays.map(\.exerciseIDs), editedFullBody, "an edited program is left alone")
        XCTAssertEqual(fullBody.summary, old.fullBody.summary)
        XCTAssertTrue(pushPullLegs.isUnedited(BuiltInPrograms.pushPullLegs, exercises: exercises))
        XCTAssertEqual(pushPullLegs.summary, "My push day comes first.", "a summary the lifter wrote stays")
        XCTAssertTrue(arms.isUnedited(BuiltInPrograms.upperLowerArmsShoulders, exercises: exercises), "an unchanged built-in is untouched")
        XCTAssertEqual(settings.activeProgramID, upperLower.id)

        // Running again changes nothing.
        let after = upperLower.orderedDays.map { ($0.exerciseIDs, $0.setCountsByExerciseID) }
        Seeder.ensurePrograms(context: context)
        XCTAssertEqual(upperLower.orderedDays.map(\.exerciseIDs), after.map(\.0))
        XCTAssertEqual(upperLower.orderedDays.map(\.setCountsByExerciseID), after.map(\.1))
    }

    /// Every older definition still names its own built-in, with the same day names, so an
    /// unedited copy can be updated in place.
    func testEveryOlderDefinitionHasACurrentOneWithTheSameDays() {
        for previous in PreviousBuiltInPrograms.all {
            let current = BuiltInPrograms.named(previous.name)
            XCTAssertNotNil(current, previous.name)
            XCTAssertEqual(current?.days.map(\.name), previous.days.map(\.name), previous.name)
            XCTAssertNotEqual(current, previous, "\(previous.name) has not changed, so it needs no entry")
        }
    }

    @MainActor
    func testFreshInstallGetsEveryBuiltInWithItsSummary() throws {
        let context = try makeContext()
        Seeder.prepare(context: context)
        let programs = try context.fetch(FetchDescriptor<Program>())
        XCTAssertEqual(Set(programs.map(\.name)), Set(BuiltInPrograms.all.map(\.name)))
        XCTAssertEqual(programs.count, BuiltInPrograms.all.count)
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        for program in programs {
            XCTAssertEqual(program.summary, BuiltInPrograms.named(program.name)?.summary)
            let builtIn = try XCTUnwrap(BuiltInPrograms.named(program.name))
            XCTAssertEqual(program.orderedDays.map(\.name), builtIn.days.map(\.name))
            for (day, builtInDay) in zip(program.orderedDays, builtIn.days) {
                XCTAssertEqual(day.exercises(from: exercises).map(\.name), builtInDay.exerciseNames, "\(program.name) / \(day.name)")
                for exercise in day.exercises(from: exercises) {
                    let expected = builtInDay.sets[exercise.name] ?? exercise.setCount
                    XCTAssertEqual(day.setCount(for: exercise), expected, "\(program.name) / \(day.name) / \(exercise.name)")
                }
            }
            XCTAssertTrue(program.isUnedited(builtIn, exercises: exercises))
        }
        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertEqual(settings.activeProgram(in: programs)?.name, BuiltInPrograms.upperLower.name)
        XCTAssertEqual(Seeder.offeredBuiltInPrograms(settings), Set(BuiltInPrograms.all.map(\.name)))

        // Running again adds nothing.
        Seeder.prepare(context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Program>()), BuiltInPrograms.all.count)
    }

    @MainActor
    func testOlderInstallGetsOnlyTheNewBuiltInsAndADeletedOneStaysDeleted() throws {
        let context = try makeContext()
        Seeder.seedIfNeeded(context: context)
        let settings = try XCTUnwrap(context.fetch(FetchDescriptor<UserSettings>()).first)
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        // An install from before summaries and the offered list: it kept Upper / Lower and Full
        // Body, deleted Push / Pull / Legs, renamed a lift and made a program of its own.
        let upperLower = Program.make(from: BuiltInPrograms.upperLower, exercises: exercises)
        let fullBody = Program.make(from: BuiltInPrograms.fullBody, exercises: exercises)
        let mine = Program(name: "Mine")
        for program in [upperLower, fullBody, mine] {
            program.summary = ""
            context.insert(program)
        }
        let bench = try XCTUnwrap(exercises.first { $0.name == "Barbell Bench Press" })
        bench.name = "Bench"
        settings.activeProgramID = fullBody.id
        XCTAssertEqual(settings.offeredBuiltInProgramsRaw, "")
        context.saveOrLog()

        Seeder.prepare(context: context)

        var programs = try context.fetch(FetchDescriptor<Program>())
        let expected = Set([upperLower.name, fullBody.name, "Mine"] + newBuiltIns.map(\.name))
        XCTAssertEqual(Set(programs.map(\.name)), expected)
        XCTAssertEqual(programs.count, expected.count)
        XCTAssertFalse(programs.contains { $0.name == BuiltInPrograms.pushPullLegs.name }, "a deleted original is not brought back")
        XCTAssertEqual(upperLower.summary, BuiltInPrograms.upperLower.summary, "an older built-in gets its summary")
        XCTAssertEqual(fullBody.summary, BuiltInPrograms.fullBody.summary)
        XCTAssertEqual(mine.summary, "", "a program the lifter made has none")
        XCTAssertEqual(settings.activeProgram(in: programs)?.id, fullBody.id, "the active program is kept")
        XCTAssertEqual(Seeder.offeredBuiltInPrograms(settings), Set(BuiltInPrograms.all.map(\.name)))
        let twoDay = try XCTUnwrap(programs.first { $0.name == BuiltInPrograms.fullBodyTwoDay.name })
        XCTAssertTrue(twoDay.orderedDays[0].exerciseIDs.contains(bench.id), "a renamed lift is still found by its library name")

        // The lifter deletes one of the new ones: it stays deleted.
        context.delete(twoDay)
        context.saveOrLog()
        Seeder.prepare(context: context)
        programs = try context.fetch(FetchDescriptor<Program>())
        XCTAssertFalse(programs.contains { $0.name == BuiltInPrograms.fullBodyTwoDay.name })
        XCTAssertEqual(programs.count, expected.count - 1)
    }

    @MainActor
    func testABuiltInIsNotAddedBesideAProgramWithItsName() throws {
        let context = try makeContext()
        Seeder.seedIfNeeded(context: context)
        let own = Program(name: BuiltInPrograms.torsoLimbs.name)
        context.insert(own)
        context.saveOrLog()

        Seeder.ensurePrograms(context: context)

        let programs = try context.fetch(FetchDescriptor<Program>())
        XCTAssertEqual(programs.filter { $0.name == BuiltInPrograms.torsoLimbs.name }.count, 1)
        XCTAssertEqual(own.summary, BuiltInPrograms.torsoLimbs.summary, "filled by name, like any built-in seeded before summaries")
        XCTAssertFalse(programs.contains { $0.name == BuiltInPrograms.upperLower.name }, "with programs present, the originals count as offered")
    }
}
