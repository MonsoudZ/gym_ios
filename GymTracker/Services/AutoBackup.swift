import Foundation
import SwiftData

/// A weekly copy of the CSV export in the app's Documents folder, shown in the Files app under
/// On My iPhone → GymTracker → Backups (DESIGN.md §6). Documents is part of the phone's iCloud
/// or computer backup, so a lost phone does not lose more than a week. The files are the same
/// ones Settings → Export writes, and import back the same way.
enum AutoBackup {
    static var folder: URL {
        URL.documentsDirectory.appending(path: "Backups", directoryHint: .isDirectory)
    }

    /// The day-named folders in `folder`.
    static func existingFolders() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
    }

    static var lastBackup: Date? { BackupSchedule.lastBackup(folders: existingFolders()) }

    /// Runs when the setting is on, a week has passed since the last one, and there is
    /// something to save. Never during UI tests, whose store is a throwaway fixture.
    static func runIfDue(context: ModelContext, now: Date = .now) {
        guard !ProcessInfo.processInfo.arguments.contains("--ui-testing"),
              let settings = try? context.fetch(FetchDescriptor<UserSettings>()).first, settings.autoBackupEnabled,
              BackupSchedule.isDue(lastBackup: lastBackup, now: now) else { return }
        do {
            try run(context: context, now: now)
        } catch {
            print("Automatic backup failed: \(error)")
        }
    }

    /// Writes today's backup (replacing one already written today) and removes the oldest past
    /// `BackupSchedule.keep`. Returns the files written; none when nothing is logged yet, in
    /// which case no folder is left behind.
    @discardableResult
    static func run(context: ModelContext, now: Date = .now) throws -> [URL] {
        let today = folder.appending(path: CSVExport.day(now), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let urls = try CSVExport.writeFiles(context: context, now: now, into: today)
        if urls.isEmpty { try? FileManager.default.removeItem(at: today) }
        for name in BackupSchedule.foldersToRemove(existingFolders()) {
            try? FileManager.default.removeItem(at: folder.appending(path: name, directoryHint: .isDirectory))
        }
        return urls
    }
}
