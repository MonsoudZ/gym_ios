import XCTest
import SwiftData
@testable import GymTracker

/// setup.json against a real store: what one phone writes, a fresh install restores, onto its own
/// seeded library and programs, without doubling a lift or touching history.
final class SetupBackupTests: XCTestCase {
    private var containers: [ModelContainer] = []

    @MainActor
    private func makeContext() throws -> ModelContext {
        let schema = AppSchema.schema
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        containers.append(container)
        Seeder.prepare(context: container.mainContext)
        return container.mainContext
    }

    override func tearDown() {
        containers = []
        super.tearDown()
    }

    @MainActor
    func testAFreshInstallGetsTheOldPhonesSetupBack() throws {
        let old = try makeContext()
        let settings = try XCTUnwrap(try old.fetch(FetchDescriptor<UserSettings>()).first)
        settings.usesMetric = true
        settings.goal = .leanGain
        settings.goalRatePercentPerWeek = 0.25
        settings.ageYears = 41
        settings.weeklySessionTarget = 4
        settings.cumulativeAdjustmentKcal = 200

        let exercises = try old.fetch(FetchDescriptor<Exercise>())
        let bench = try XCTUnwrap(exercises.first { $0.name == "Barbell Bench Press" })
        bench.name = "Bench"
        bench.repRangeLow = 3
        bench.repRangeHigh = 5
        bench.goalWeightKg = 120
        bench.goalReps = 3
        let custom = Exercise(name: "Landmine Press", metric: true)
        custom.notes = "half-kneeling"
        old.insert(custom)

        let mine = Program(name: "Mine")
        old.insert(mine)
        let press = mine.addDay(named: "Press")
        press.exerciseIDs = [bench.id, custom.id]
        press.setSetCount(5, for: bench)
        settings.activeProgramID = mine.id
        try old.save()

        let snapshot = try XCTUnwrap(try SetupBackup.snapshot(context: old))
        let file = try SetupSnapshot.decode(snapshot.encoded())

        let fresh = try makeContext()
        let libraryCount = try fresh.fetchCount(FetchDescriptor<Exercise>())
        let plan = SetupBackup.plan(file, context: fresh)
        XCTAssertEqual(plan.renamed.map(\.from), ["Barbell Bench Press"])
        XCTAssertEqual(plan.exercisesAdded, ["Landmine Press"])
        SetupBackup.restore(file, context: fresh)

        let restored = try fresh.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(restored.count, libraryCount + 1, "the renamed lift is restored onto the seeded one, not added beside it")
        let restoredBench = try XCTUnwrap(restored.first { $0.name == "Bench" })
        XCTAssertEqual(restoredBench.librarySpecName, "Barbell Bench Press")
        XCTAssertEqual(restoredBench.repRangeHigh, 5)
        XCTAssertEqual(restoredBench.goal, LiftGoal(weightKg: 120, reps: 3))
        XCTAssertNil(restored.first { $0.name == "Barbell Bench Press" })
        XCTAssertEqual(restored.first { $0.name == "Landmine Press" }?.notes, "half-kneeling")

        let restoredSettings = try XCTUnwrap(try fresh.fetch(FetchDescriptor<UserSettings>()).first)
        XCTAssertTrue(restoredSettings.usesMetric)
        XCTAssertEqual(restoredSettings.goal, .leanGain)
        XCTAssertEqual(restoredSettings.ageYears, 41)
        XCTAssertEqual(restoredSettings.weeklySessionTarget, 4)
        XCTAssertEqual(restoredSettings.cumulativeAdjustmentKcal, 200)
        XCTAssertTrue(restoredSettings.hasCompletedOnboarding)

        let programs = try fresh.fetch(FetchDescriptor<Program>())
        let active = try XCTUnwrap(restoredSettings.activeProgram(in: programs))
        XCTAssertEqual(active.name, "Mine")
        XCTAssertEqual(active.orderedDays.map(\.name), ["Press"])
        XCTAssertEqual(active.orderedDays[0].exercises(from: restored).map(\.name), ["Bench", "Landmine Press"])
        XCTAssertEqual(active.orderedDays[0].setCount(for: restoredBench), 5, "the day's own set count comes back")
        let restoredCustom = try XCTUnwrap(restored.first { $0.name == "Landmine Press" })
        XCTAssertEqual(active.orderedDays[0].setCount(for: restoredCustom), restoredCustom.setCount)
    }

    @MainActor
    func testRestoringOverAProgramKeepsItsMatchingDays() throws {
        let context = try makeContext()
        let program = try XCTUnwrap(try context.fetch(FetchDescriptor<Program>()).first)
        let days = program.orderedDays
        XCTAssertGreaterThanOrEqual(days.count, 2)
        let keptID = days[1].id

        var file = try XCTUnwrap(try SetupBackup.snapshot(context: context))
        let index = try XCTUnwrap(file.programs.firstIndex { $0.name == program.name })
        file.programs[index].days = [file.programs[index].days[1], .init(name: "Arms", exercises: ["Lateral Raise"])]
        SetupBackup.restore(file, context: context)

        let after = program.orderedDays
        XCTAssertEqual(after.map(\.name), [days[1].name, "Arms"])
        XCTAssertEqual(after[0].id, keptID, "the day the last workout points at keeps its id")
        XCTAssertEqual(after.map(\.order), [0, 1])
    }

    @MainActor
    func testTheExportWritesSetupBesideTheTablesOnly() throws {
        let context = try makeContext()
        let empty = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        XCTAssertTrue(try CSVExport.writeFiles(context: context, into: empty).isEmpty, "nothing logged: no setup.json either")

        context.insert(BodyweightEntry(date: .now, kg: 80))
        try context.save()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let urls = try CSVExport.writeFiles(context: context, into: folder)
        XCTAssertEqual(urls.map(\.lastPathComponent), ["bodyweight.csv", SetupSnapshot.fileName])
        XCTAssertNoThrow(try SetupSnapshot.decode(Data(contentsOf: urls[1])))
    }
}
