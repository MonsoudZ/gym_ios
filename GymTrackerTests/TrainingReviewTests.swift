import XCTest
@testable import GymTracker

final class TrainingReviewTests: XCTestCase {
    /// Gregorian, weeks start Monday, UTC: so the week boundaries in these tests do not depend on
    /// the machine's locale.
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Monday 2 March 2026, 12:00 UTC, plus `days`.
    private func date(_ days: Double) -> Date {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 12))!
        return monday.addingTimeInterval(days * 86_400)
    }

    private func review(sessions: [Double], target: Int = 3, asOf: Double, lifts: [LiftStatusInput] = [],
                        rate: Double? = nil, goalRate: Double = 0, food: [NutritionDay] = [],
                        kcal: Double = 2500, protein: Double = 160) -> TrainingReview {
        TrainingReview.compute(sessionDates: sessions.map(date), weeklyTarget: target, lifts: lifts,
                               bodyweightRate: rate, goalRate: goalRate, nutritionDays: food,
                               kcalTarget: kcal, proteinTarget: protein, asOf: date(asOf), calendar: calendar)
    }

    func testWeeksAreCalendarWeeksOldestFirst() {
        // Three sessions last week (Mon, Wed, Fri), one this week (Mon).
        let r = review(sessions: [-7, -5, -3, 0], asOf: 1)
        XCTAssertEqual(r.weeks.count, 8)
        XCTAssertEqual(r.currentWeek?.sessions, 1)
        XCTAssertEqual(r.currentWeek?.isCurrent, true)
        XCTAssertEqual(r.lastFullWeek?.sessions, 3)
        XCTAssertEqual(r.weeks.first?.start, calendar.date(byAdding: .weekOfYear, value: -7, to: calendar.dateInterval(of: .weekOfYear, for: date(1))!.start))
    }

    func testStreakCountsFullWeeksAndThisWeekOnceItIsThere() {
        // Weeks -3, -2, -1 at three each; this week has two so far.
        let sessions: [Double] = [-21, -19, -17, -14, -12, -10, -7, -5, -3, 0, 1]
        XCTAssertEqual(review(sessions: sessions, asOf: 2).streakWeeks, 3)
        XCTAssertEqual(review(sessions: sessions + [2], asOf: 2).streakWeeks, 4)
        // A short week breaks it.
        XCTAssertEqual(review(sessions: [-21, -19, -17, -14, -7, -5, -3], asOf: 2).streakWeeks, 1)
        XCTAssertEqual(review(sessions: sessions, target: 0, asOf: 2).streakWeeks, 0, "no target, no streak")
    }

    func testConsistencyNoteOnlyAfterAFullWeekOfHistory() {
        let short = review(sessions: [-10, -7, -3, 0], asOf: 1)
        XCTAssertEqual(short.notes.first?.kind, .consistency)
        XCTAssertEqual(short.headline, "Last week: 2 of 3 workouts. Showing up is what the rest of the plan depends on.")
        // Started mid last week: that partial week is not held against them.
        let newcomer = review(sessions: [-3, -2, 0], asOf: 1)
        XCTAssertFalse(newcomer.notes.contains { $0.kind == .consistency })
    }

    func testLongGapIsTheHeadline() {
        let r = review(sessions: [-20, -18], asOf: -6)
        XCTAssertEqual(r.daysSinceLastSession, 12)
        XCTAssertEqual(r.notes.first?.kind, .inactive)
        XCTAssertFalse(r.notes.contains { $0.kind == .consistency }, "one nudge about showing up, not two")
    }

    func testProteinShortfallNeedsFourLoggedDays() {
        let low = (1...5).map { NutritionDay(date: date(-Double($0)), kcal: 2400, protein: 120) }
        let r = review(sessions: [-7, -5, -3, -1], asOf: 0, food: low)
        XCTAssertEqual(r.nutrition?.loggedDays, 5)
        XCTAssertEqual(r.nutrition?.averageProtein ?? 0, 120, accuracy: 1e-9)
        XCTAssertEqual(r.nutrition?.proteinDaysHit, 0)
        XCTAssertTrue(r.notes.contains { $0.kind == .protein })
        let few = review(sessions: [-7, -5, -3, -1], asOf: 0, food: Array(low.prefix(3)))
        XCTAssertFalse(few.notes.contains { $0.kind == .protein })
    }

    func testTodayAndEntriesOverAWeekOldAreLeftOut() {
        let food = [NutritionDay(date: date(0), kcal: 500, protein: 10),
                    NutritionDay(date: date(-8), kcal: 9000, protein: 900),
                    NutritionDay(date: date(-1), kcal: 1200, protein: 80),
                    NutritionDay(date: date(-1).addingTimeInterval(3600), kcal: 1300, protein: 90)]
        let r = review(sessions: [], asOf: 0, food: food)
        XCTAssertEqual(r.nutrition?.loggedDays, 1)
        XCTAssertEqual(r.nutrition?.averageKcal ?? 0, 2500, accuracy: 1e-9, "a day's entries add up")
        XCTAssertEqual(r.nutrition?.proteinDaysHit, 1)
    }

    func testBodyweightNoteOutsideTheHoldBand() {
        XCTAssertTrue(review(sessions: [-1], asOf: 0, rate: 0.6, goalRate: 0.25).notes.contains { $0.kind == .bodyweight })
        XCTAssertFalse(review(sessions: [-1], asOf: 0, rate: 0.3, goalRate: 0.25).notes.contains { $0.kind == .bodyweight })
    }

    func testLiftTrends() {
        let lifts = [
            LiftStatusInput(name: "Bench", e1RM: [DatedValue(date: date(-35), value: 100), DatedValue(date: date(-1), value: 104)],
                            isStalled: false, lastTrained: date(-1)),
            LiftStatusInput(name: "Squat", e1RM: [DatedValue(date: date(-35), value: 140), DatedValue(date: date(-2), value: 140.2)],
                            isStalled: false, lastTrained: date(-2)),
            LiftStatusInput(name: "Press", e1RM: [DatedValue(date: date(-35), value: 60), DatedValue(date: date(-3), value: 65)],
                            isStalled: true, lastTrained: date(-3)),
            LiftStatusInput(name: "Curl", e1RM: [DatedValue(date: date(-3), value: 40)], isStalled: false, lastTrained: date(-3)),
            LiftStatusInput(name: "Row", e1RM: [DatedValue(date: date(-20), value: 80), DatedValue(date: date(-2), value: 84)],
                            isStalled: false, lastTrained: date(-2)),
            LiftStatusInput(name: "Old", e1RM: [DatedValue(date: date(-60), value: 50)], isStalled: false, lastTrained: date(-60)),
        ]
        let r = review(sessions: [-3, -2, -1], asOf: 0, lifts: lifts)
        XCTAssertEqual(r.lifts.map(\.name), ["Press", "Bench", "Row", "Squat", "Curl"], "stalled first; lifts not trained in four weeks left out")
        XCTAssertEqual(r.lifts.map(\.trend), [.stalled, .climbing, .climbing, .holding, .new])
        XCTAssertEqual(r.lifts[1].change ?? 0, 4, accuracy: 1e-9)
        XCTAssertEqual(r.lifts[2].changePercent ?? 0, 5, accuracy: 1e-9, "a lift younger than four weeks compares with its first session")
        XCTAssertTrue(r.notes.contains { $0.kind == .stalled && $0.text.hasPrefix("Stalled: Press.") })
    }

    func testOnTrackWhenNothingNeedsAttention() {
        let lifts = [LiftStatusInput(name: "Bench", e1RM: [DatedValue(date: date(-35), value: 100), DatedValue(date: date(-1), value: 104)],
                                     isStalled: false, lastTrained: date(-1))]
        let r = review(sessions: [-14, -12, -10, -7, -5, -3], asOf: 0, lifts: lifts)
        XCTAssertEqual(r.notes.map(\.kind), [.onTrack])
        XCTAssertEqual(r.headline, "On track: 3 of 3 workouts last week, 1 lift climbing, 2 weeks in a row on target.")
        XCTAssertEqual(review(sessions: [], asOf: 0).headline, "Log a workout to start the review.")
    }
}
