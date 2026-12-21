import Foundation

/// When the automatic backup runs and which old ones it removes (DESIGN.md §6). Each backup is a
/// folder named by its day ("2026-12-21") holding the same CSV files as Settings → Export.
nonisolated enum BackupSchedule {
    static let intervalDays = 7
    /// Backups kept; the oldest beyond this are removed after a new one is written.
    static let keep = 8

    /// The day a backup folder is named for, or nil for anything else in the folder.
    static func date(ofFolder name: String, calendar: Calendar = .current) -> Date? {
        let parts = name.split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components),
              calendar.dateComponents([.year, .month, .day], from: date) == components else { return nil }
        return date
    }

    static func lastBackup(folders: [String], calendar: Calendar = .current) -> Date? {
        folders.compactMap { date(ofFolder: $0, calendar: calendar) }.max()
    }

    /// Due when there is none yet, or the newest is `intervalDays` or more calendar days old.
    static func isDue(lastBackup: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let lastBackup else { return true }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastBackup), to: calendar.startOfDay(for: now)).day ?? 0
        return days >= intervalDays
    }

    /// Backup folders past the newest `keep`, oldest last. Anything not named like a backup is left alone.
    static func foldersToRemove(_ folders: [String], keep: Int = keep, calendar: Calendar = .current) -> [String] {
        let dated = folders.compactMap { name in date(ofFolder: name, calendar: calendar).map { (name, $0) } }
            .sorted { $0.1 > $1.1 }
        return dated.dropFirst(max(0, keep)).map(\.0)
    }
}
