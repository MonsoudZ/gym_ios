import XCTest
@testable import GymTracker

final class VolumeHistoryTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Monday 2 March 2026, 12:00 UTC, plus `days`.
    private func date(_ days: Double) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 12))!.addingTimeInterval(days * 86_400)
    }

    private let bench = [MuscleWeight(muscle: .chest, weight: 1), MuscleWeight(muscle: .triceps, weight: 0.5)]

    private func sets(_ day: Double, _ count: Int, warmups: Int = 0) -> [DatedVolumeSet] {
        Array(repeating: DatedVolumeSet(date: date(day), set: VolumeSet(muscles: bench)), count: count)
            + Array(repeating: DatedVolumeSet(date: date(day), set: VolumeSet(muscles: bench, isWarmup: true)), count: warmups)
    }

    func testCalendarWeeksOldestFirstWithWeightsAndNoWarmups() {
        let history = VolumeTracker.weeklyHistory(sets(-14, 4) + sets(-10, 4, warmups: 3) + sets(-7, 6) + sets(1, 3),
                                                  weeks: 4, asOf: date(2), calendar: calendar)
        XCTAssertEqual(history.count, 4)
        XCTAssertEqual(history.map { $0.sets[.chest] ?? 0 }, [0, 8, 6, 3])
        XCTAssertEqual(history.map { $0.sets[.triceps] ?? 0 }, [0, 4, 3, 1.5])
        XCTAssertEqual(history.map(\.isCurrent), [false, false, false, true])
        XCTAssertEqual(history.last?.start, calendar.dateInterval(of: .weekOfYear, for: date(2))!.start)
    }

    func testSetsAfterAsOfAndBeforeTheWindowAreLeftOut() {
        let history = VolumeTracker.weeklyHistory(sets(-60, 10) + sets(5, 10), weeks: 2, asOf: date(1), calendar: calendar)
        XCTAssertEqual(history.map { $0.sets[.chest] ?? 0 }, [0, 0])
    }

    func testAverageCountsFullWeeksFromTheFirstTrainedOne() {
        // Weeks: 0, 0, 8, 6, current 3 → (8 + 6) / 2, the empty weeks before training began and
        // the unfinished current week left out.
        let history = VolumeTracker.weeklyHistory(sets(-14, 8) + sets(-7, 6) + sets(1, 3), weeks: 5, asOf: date(2), calendar: calendar)
        XCTAssertEqual(VolumeTracker.averageOfFullWeeks(history, muscle: .chest), 7)
        // A gap after training began does count, as zero.
        let gap = VolumeTracker.weeklyHistory(sets(-21, 9), weeks: 5, asOf: date(2), calendar: calendar)
        XCTAssertEqual(VolumeTracker.averageOfFullWeeks(gap, muscle: .chest), 3)
        XCTAssertNil(VolumeTracker.averageOfFullWeeks(history, muscle: .quads))
    }
}
