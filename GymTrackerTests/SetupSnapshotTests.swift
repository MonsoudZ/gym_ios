import XCTest
@testable import GymTracker

final class SetupSnapshotTests: XCTestCase {
    private func exercise(_ name: String, spec: String? = nil, goal: (Double, Int)? = nil) -> SetupSnapshot.ExerciseSetup {
        SetupSnapshot.ExerciseSetup(name: name, librarySpecName: spec, notes: "cue: \(name)",
                                    muscles: [MuscleWeight(muscle: .chest, weight: 1)], repRangeLow: 6, repRangeHigh: 10,
                                    increment: 2.5, setCount: 3, rpeCap: 9, startingWeight: nil, restSeconds: 150,
                                    goalWeightKg: goal?.0, goalReps: goal?.1)
    }

    private func snapshot(exercises: [SetupSnapshot.ExerciseSetup], programs: [SetupSnapshot.ProgramSetup] = []) -> SetupSnapshot {
        SetupSnapshot(version: SetupSnapshot.currentVersion, exportedAt: Date(timeIntervalSince1970: 1_780_000_000),
                      exercises: exercises, programs: programs, activeProgram: programs.first?.name,
                      settings: SetupSnapshot.SettingsSetup(
                        usesMetric: false, repStyle: "balanced", goal: "leanGain", goalRatePercentPerWeek: 0.25,
                        proteinPerKgOverride: nil, fatFloorPerKg: 0.6, heightCm: 180, ageYears: 35, isMale: true,
                        activityFactor: 1.5, assumedWeightKg: 82, cumulativeAdjustmentKcal: 150,
                        lastAdjustmentDate: Date(timeIntervalSince1970: 1_779_000_000),
                        weeklySessionTarget: 4, autoBackupEnabled: true))
    }

    func testRoundTripsThroughJSON() throws {
        let original = snapshot(exercises: [exercise("Bench", spec: "Bench Press", goal: (100, 5)), exercise("Row")],
                                programs: [.init(name: "Upper / Lower", days: [.init(name: "Upper", exercises: ["Bench", "Row"])])])
        XCTAssertEqual(try SetupSnapshot.decode(original.encoded()), original)
    }

    func testPlatesRoundTripAndOlderFilesHaveNone() throws {
        var original = snapshot(exercises: [exercise("Bench")])
        original.settings.missingPoundPlates = "2.5,35.0"
        original.settings.heldTargetKcal = 2450
        XCTAssertEqual(try SetupSnapshot.decode(original.encoded()).settings.missingPoundPlates, "2.5,35.0")
        XCTAssertEqual(try SetupSnapshot.decode(original.encoded()).settings.heldTargetKcal, 2450)

        // A file from before the plate line: the keys are absent, not empty.
        let plain = snapshot(exercises: [exercise("Bench")])
        var json = try JSONSerialization.jsonObject(with: plain.encoded()) as! [String: Any]
        var settings = json["settings"] as! [String: Any]
        settings.removeValue(forKey: "missingPoundPlates")
        settings.removeValue(forKey: "missingKilogramPlates")
        json["settings"] = settings
        let old = try SetupSnapshot.decode(JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.settings.missingPoundPlates)
        XCTAssertNil(old.settings.missingKilogramPlates)
        XCTAssertNil(old.settings.heldTargetKcal)
    }

    func testRefusesFilesItCannotRead() {
        XCTAssertThrowsError(try SetupSnapshot.decode(Data("date,kg\n".utf8))) {
            XCTAssertEqual($0 as? SetupSnapshotError, .notASetupFile)
        }
        XCTAssertThrowsError(try SetupSnapshot.decode(Data(#"{"name": "x"}"#.utf8))) {
            XCTAssertEqual($0 as? SetupSnapshotError, .notASetupFile, "JSON, but not ours")
        }
        XCTAssertThrowsError(try SetupSnapshot.decode(Data(#"{"version": 1}"#.utf8))) {
            XCTAssertEqual($0 as? SetupSnapshotError, .notASetupFile, "ours in name only")
        }
        XCTAssertThrowsError(try SetupSnapshot.decode(Data(#"{"version": 2}"#.utf8))) {
            XCTAssertEqual($0 as? SetupSnapshotError, .newerVersion(2))
        }
    }

    func testPlanMatchesByNameThenByLibraryEntry() {
        let file = snapshot(
            exercises: [exercise("Bench", spec: "Bench Press", goal: (100, 5)), exercise("Squat", spec: "Squat", goal: (140, 3)),
                        exercise("My Row")],
            programs: [.init(name: "Upper / Lower", days: [.init(name: "Upper", exercises: ["Bench", "Mystery", "Curl"])]),
                       .init(name: "Mine", days: [])])
        let plan = SetupRestorePlan.make(file,
                                         existing: [.init(name: "Bench Press", librarySpecName: "Bench Press"),
                                                    .init(name: "Squat", librarySpecName: "Squat"),
                                                    .init(name: "Curl", librarySpecName: nil)],
                                         existingPrograms: ["Upper / Lower"])
        XCTAssertEqual(plan.matches, ["Bench": "Bench Press", "Squat": "Squat"])
        XCTAssertEqual(plan.renamed.map(\.from), ["Bench Press"])
        XCTAssertEqual(plan.renamed.map(\.to), ["Bench"])
        XCTAssertEqual(plan.exercisesAdded, ["My Row"])
        XCTAssertEqual(plan.programsReplaced, ["Upper / Lower"])
        XCTAssertEqual(plan.programsAdded, ["Mine"])
        XCTAssertEqual(plan.missingExercises, ["Mystery"], "Curl is on the phone, so its slot resolves")
        XCTAssertEqual(plan.goals, 2)
    }

    func testALibraryLiftTheFileNamesItselfIsNotTakenByARenamedCopy() {
        let file = snapshot(exercises: [exercise("Bench", spec: "Bench Press"), exercise("Bench Press", spec: "Bench Press")])
        let plan = SetupRestorePlan.make(file, existing: [.init(name: "Bench Press", librarySpecName: "Bench Press")], existingPrograms: [])
        XCTAssertEqual(plan.matches, ["Bench Press": "Bench Press"])
        XCTAssertEqual(plan.exercisesAdded, ["Bench"])
        XCTAssertTrue(plan.renamed.isEmpty)
    }
}
