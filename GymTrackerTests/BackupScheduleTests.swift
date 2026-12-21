import XCTest
@testable import GymTracker

final class BackupScheduleTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    func testOnlyRealDayNamesAreBackups() {
        XCTAssertEqual(BackupSchedule.date(ofFolder: "2026-12-21", calendar: calendar), day(2026, 12, 21))
        for name in ["2026-02-30", "2026-1-05", "notes", "2026-12-21 copy", ".DS_Store", "26-12-21"] {
            XCTAssertNil(BackupSchedule.date(ofFolder: name, calendar: calendar), name)
        }
        XCTAssertEqual(BackupSchedule.lastBackup(folders: ["2026-11-30", "junk", "2026-12-07"], calendar: calendar), day(2026, 12, 7))
    }

    func testDueAfterSevenCalendarDays() {
        XCTAssertTrue(BackupSchedule.isDue(lastBackup: nil, now: day(2026, 12, 21), calendar: calendar))
        XCTAssertFalse(BackupSchedule.isDue(lastBackup: day(2026, 12, 15), now: day(2026, 12, 21, hour: 23), calendar: calendar))
        XCTAssertTrue(BackupSchedule.isDue(lastBackup: day(2026, 12, 14), now: day(2026, 12, 21, hour: 1), calendar: calendar))
    }

    func testOldestBeyondTheKeptOnesAreRemoved() {
        let folders = ["2026-10-05", "2026-12-21", "keep me", "2026-11-02", "2026-12-14"]
        XCTAssertEqual(BackupSchedule.foldersToRemove(folders, keep: 2, calendar: calendar), ["2026-11-02", "2026-10-05"])
        XCTAssertEqual(BackupSchedule.foldersToRemove(folders, keep: 8, calendar: calendar), [])
    }
}
