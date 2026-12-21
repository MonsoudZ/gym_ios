import XCTest
@testable import GymTracker

final class LiftGoalTests: XCTestCase {
    private func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: n * 86_400) }
    private func session(_ n: Double, _ weight: Double, _ reps: Int) -> SessionResult {
        SessionResult(date: day(n), sets: [LoggedSet(weight: 20, reps: 10, isWarmup: true), LoggedSet(weight: weight, reps: reps, rpe: 8)])
    }

    func testGoalE1RMIsOnlyTrustedUpToTenReps() {
        XCTAssertEqual(LiftGoal(weightKg: 100, reps: 5).e1RM ?? 0, 100 * (1 + 5.0 / 30), accuracy: 1e-9)
        XCTAssertNil(LiftGoal(weightKg: 60, reps: 15).e1RM)
    }

    func testMetNeedsTheWeightForTheRepsOnAWorkingSet() {
        let goal = LiftGoal(weightKg: 100, reps: 5)
        XCTAssertNil(goal.firstMet(in: [session(1, 100, 4), session(2, 95, 8)]), "a higher e1RM is not the goal")
        XCTAssertEqual(goal.firstMet(in: [session(9, 102.5, 5), session(5, 100, 6)]), day(5), "the first set that reached it")
        let warmupOnly = SessionResult(date: day(3), sets: [LoggedSet(weight: 100, reps: 5, isWarmup: true)])
        XCTAssertNil(goal.firstMet(in: [warmupOnly]))
    }

    func testWeeklyRateIsTheLeastSquaresSlope() throws {
        // +1 kg every 7 days, exactly.
        let points = (0..<6).map { DatedValue(date: day(Double($0) * 7), value: 100 + Double($0)) }
        XCTAssertEqual(try XCTUnwrap(GoalProjection.weeklyRate(points, asOf: day(35))), 1, accuracy: 1e-9)
    }

    func testWeeklyRateNeedsThreePointsOverThreeWeeks() {
        let two = [DatedValue(date: day(0), value: 100), DatedValue(date: day(28), value: 104)]
        XCTAssertNil(GoalProjection.weeklyRate(two, asOf: day(28)))
        let short = (0..<5).map { DatedValue(date: day(Double($0) * 4), value: 100 + Double($0)) }   // 16 days
        XCTAssertNil(GoalProjection.weeklyRate(short, asOf: day(16)))
    }

    func testWeeklyRateIgnoresPointsOutsideTheWindow() throws {
        // An old fast climb, then twelve flat weeks: the rate is the flat part.
        var points = (0..<4).map { DatedValue(date: day(Double($0) * 7), value: 60 + Double($0) * 5) }
        points += (0..<12).map { DatedValue(date: day(200 + Double($0) * 7), value: 100) }
        XCTAssertEqual(try XCTUnwrap(GoalProjection.weeklyRate(points, asOf: day(277))), 0, accuracy: 1e-9)
    }

    func testProjectionAtTheRecentRate() throws {
        // 100 × 5 goal → e1RM 116.67. Sessions climb 1 kg of e1RM a week from 105.
        let goal = LiftGoal(weightKg: 100, reps: 5)
        let start = 105 / (1 + 5.0 / 30)
        let history = (0..<6).map { n in session(Double(n) * 7, (start + Double(n) / (1 + 5.0 / 30)), 5) }
        let status = GoalProjection.status(goal: goal, history: history, asOf: day(35))
        XCTAssertEqual(status.ratePerWeek ?? 0, 1, accuracy: 1e-6)
        XCTAssertEqual(status.currentE1RM ?? 0, 110, accuracy: 1e-6)
        guard case .onTrack(let weeks, let date) = status.outcome else { return XCTFail("expected a projection, got \(status.outcome)") }
        XCTAssertEqual(weeks, 116.6667 - 110, accuracy: 1e-3)
        XCTAssertEqual(date.timeIntervalSince(day(35)) / 86_400, weeks * 7, accuracy: 1e-6)
        XCTAssertEqual(status.progress ?? 0, 110 / 116.6667, accuracy: 1e-4)
    }

    func testCurrentIsTheBestOfTheLastFourWeeks() {
        // A deload last session does not knock the goal's progress back.
        let history = [session(0, 90, 5), session(14, 100, 5), session(21, 90, 5)]
        let status = GoalProjection.status(goal: LiftGoal(weightKg: 120, reps: 1), history: history, asOf: day(22))
        XCTAssertEqual(status.currentE1RM ?? 0, 100 * (1 + 5.0 / 30), accuracy: 1e-9)
    }

    func testFlatOrFallingLiftsGetNoDate() {
        let flat = (0..<5).map { session(Double($0) * 7, 100, 5) }
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 110, reps: 5), history: flat, asOf: day(28)).outcome, .notClimbing)
        // Rising, but so slowly the goal is more than two years out.
        let crawl = (0..<5).map { session(Double($0) * 7, 100 + Double($0) * 0.01, 5) }
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 150, reps: 5), history: crawl, asOf: day(28)).outcome, .notClimbing)
    }

    func testOutcomesForMetUnprojectableAndThin() {
        let history = [session(0, 100, 5), session(7, 102.5, 5)]
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 100, reps: 5), history: history, asOf: day(8)).outcome, .met(day(0)))
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 110, reps: 5), history: history, asOf: day(8)).outcome, .needsHistory)
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 80, reps: 15), history: history, asOf: day(8)).outcome, .noProjection)
        // The e1RM is past the goal's but no set has done the goal yet.
        let heavy = [session(0, 110, 2)]
        XCTAssertEqual(GoalProjection.status(goal: LiftGoal(weightKg: 100, reps: 5), history: heavy, asOf: day(1)).outcome, .onTrack(weeks: 0, date: day(1)))
    }

    func testSessionsAfterAsOfAreIgnored() {
        let history = [session(0, 100, 5), session(30, 120, 5)]
        XCTAssertNotEqual(GoalProjection.status(goal: LiftGoal(weightKg: 120, reps: 5), history: history, asOf: day(10)).outcome, .met(day(30)))
    }
}
