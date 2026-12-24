import Foundation

/// What the CSV files leave out: programs, each exercise's settings and goal, and Settings
/// (DESIGN.md §6). Written beside them as `setup.json`, so a backup brings back the whole app, not
/// only its history. Exercises are named, not referred to by id, so the file restores onto a fresh
/// install whose ids differ.
nonisolated struct SetupSnapshot: Codable, Equatable, Sendable {
    static let fileName = "setup.json"
    static let currentVersion = 1

    var version: Int
    var exportedAt: Date
    var exercises: [ExerciseSetup]
    var programs: [ProgramSetup]
    var activeProgram: String?
    var settings: SettingsSetup

    struct ExerciseSetup: Codable, Equatable, Sendable {
        var name: String
        var librarySpecName: String?
        var notes: String?
        var muscles: [MuscleWeight]
        var repRangeLow: Int
        var repRangeHigh: Int
        var increment: Double
        var setCount: Int
        var rpeCap: Double
        var startingWeight: Double?
        var restSeconds: Int
        var goalWeightKg: Double?
        var goalReps: Int?
    }

    struct ProgramSetup: Codable, Equatable, Sendable {
        var name: String
        var days: [DaySetup]
    }

    struct DaySetup: Codable, Equatable, Sendable {
        var name: String
        /// Exercise names, in order.
        var exercises: [String]
        /// Names of exercises supersetted with the next one. Absent from older files.
        var supersetWithNext: [String]? = nil
        /// Sets on this day where they differ from the exercise's own, by name. Absent from older files.
        var sets: [String: Int]? = nil
    }

    /// The choices the lifter made in Settings and onboarding, and the nutrition engine's running
    /// adjustment so the calorie target carries on where it was. Health and reminder switches are
    /// left out: turning them on asks the phone for permission, which a restore cannot do.
    struct SettingsSetup: Codable, Equatable, Sendable {
        var usesMetric: Bool
        var repStyle: String
        var goal: String
        var goalRatePercentPerWeek: Double
        var proteinPerKgOverride: Double?
        var fatFloorPerKg: Double
        var heightCm: Double
        var ageYears: Int
        var isMale: Bool
        var activityFactor: Double
        var assumedWeightKg: Double
        var cumulativeAdjustmentKcal: Double
        var lastAdjustmentDate: Date?
        var weeklySessionTarget: Int
        var autoBackupEnabled: Bool
        /// Optional: files written before the plate line have neither.
        var missingPoundPlates: String? = nil
        var missingKilogramPlates: String? = nil
        /// The weekly check's held calorie target. Absent from older files: the target is then
        /// the formula estimate until the next check.
        var heldTargetKcal: Double? = nil
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> SetupSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        struct Header: Decodable { var version: Int? }
        guard let header = try? decoder.decode(Header.self, from: data), let version = header.version else {
            throw SetupSnapshotError.notASetupFile
        }
        guard version <= currentVersion else { throw SetupSnapshotError.newerVersion(version) }
        do {
            return try decoder.decode(SetupSnapshot.self, from: data)
        } catch {
            throw SetupSnapshotError.notASetupFile
        }
    }
}

nonisolated enum SetupSnapshotError: Error, LocalizedError, Equatable {
    case notASetupFile
    case newerVersion(Int)

    var errorDescription: String? {
        switch self {
        case .notASetupFile: "This is not a setup.json from this app's export."
        case .newerVersion: "This file comes from a newer version of the app. Update the app, then restore it."
        }
    }
}

/// An exercise already on the phone, as the restore plan sees it.
nonisolated struct ExistingExercise: Hashable, Sendable {
    var name: String
    var librarySpecName: String?
}

/// What restoring a snapshot will do, worked out before anything is written so the screen can say
/// it first. Nothing already here is deleted: an exercise or program the file does not name is
/// kept as it is.
///
/// An exercise in the file is matched to one here by name, or else, for a library lift renamed on
/// the old phone ("Bench" for Barbell Bench Press), by the library entry it came from, provided no
/// other line of the file claims that one by name. The match is renamed rather than a second copy
/// of the lift added beside it.
nonisolated struct SetupRestorePlan: Equatable, Sendable {
    /// File name → the name of the exercise here it restores onto. Absent: added as new.
    var matches: [String: String]
    /// Exercises the file names that are not here yet.
    var exercisesAdded: [String]
    /// Programs already here whose days the file replaces.
    var programsReplaced: [String]
    var programsAdded: [String]
    /// Names a program day lists that neither the file nor this phone has; those slots are dropped.
    var missingExercises: [String]
    var goals: Int

    var exercisesUpdated: Int { matches.count }
    /// Matches made through the library entry: (name here, name it takes).
    var renamed: [(from: String, to: String)] {
        matches.filter { $0.key != $0.value }.map { (from: $0.value, to: $0.key) }.sorted { $0.to < $1.to }
    }

    static func make(_ snapshot: SetupSnapshot, existing: [ExistingExercise], existingPrograms: Set<String>) -> SetupRestorePlan {
        let fileNames = Set(snapshot.exercises.map(\.name))
        let existingNames = Set(existing.map(\.name))
        var matches: [String: String] = [:]
        var claimed = existingNames.intersection(fileNames)
        var added: [String] = []
        for exercise in snapshot.exercises {
            if existingNames.contains(exercise.name) {
                matches[exercise.name] = exercise.name
            } else if let spec = exercise.librarySpecName,
                      let match = existing.first(where: { $0.librarySpecName == spec && !claimed.contains($0.name) }) {
                matches[exercise.name] = match.name
                claimed.insert(match.name)
            } else {
                added.append(exercise.name)
            }
        }
        let referenced = snapshot.programs.flatMap { $0.days.flatMap(\.exercises) }
        var missing: [String] = []
        for name in referenced where !fileNames.contains(name) && !existingNames.contains(name) && !missing.contains(name) {
            missing.append(name)
        }
        return SetupRestorePlan(
            matches: matches,
            exercisesAdded: added,
            programsReplaced: snapshot.programs.map(\.name).filter { existingPrograms.contains($0) },
            programsAdded: snapshot.programs.map(\.name).filter { !existingPrograms.contains($0) },
            missingExercises: missing,
            goals: snapshot.exercises.filter { ($0.goalWeightKg ?? 0) > 0 && ($0.goalReps ?? 0) > 0 }.count)
    }
}
