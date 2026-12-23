import XCTest
@testable import GymTracker

final class ProgramAnalysisTests: XCTestCase {
    private func lift(_ muscles: [(Muscle, Double)], sets: Int = 3, rest: Int = 120) -> PlannedLift {
        PlannedLift(id: UUID(), muscles: muscles.map { MuscleWeight(muscle: $0.0, weight: $0.1) }, setCount: sets, restSeconds: rest)
    }

    func testWeeklySetsFollowTheProgramAndTheSessionsAWeek() {
        let bench = lift([(.chest, 1), (.triceps, 0.5)], sets: 4)
        let fly = lift([(.chest, 1)], sets: 3)
        let squat = lift([(.quads, 1), (.glutes, 0.5)], sets: 4)
        let days = [PlannedDay(name: "Upper", lifts: [bench, fly]), PlannedDay(name: "Lower", lifts: [squat]),
                    PlannedDay(name: "Upper 2", lifts: [bench]), PlannedDay(name: "Lower 2", lifts: [squat])]
        let week = ProgramAnalysis.analyze(days)
        XCTAssertEqual(week.sessionsPerWeek, 4)
        XCTAssertEqual(week.weeklySets[.chest], 11)
        XCTAssertEqual(week.weeklySets[.triceps], 4)
        XCTAssertEqual(week.weeklySets[.quads], 8)
        XCTAssertEqual(week.frequency[.chest], 2)
        XCTAssertEqual(week.frequency[.glutes], 2, "two weighted sets a day counts as training it")

        // The same four days done three times a week: three quarters of a rotation.
        let three = ProgramAnalysis.analyze(days, sessionsPerWeek: 3)
        XCTAssertEqual(three.weeklySets[.chest], 8.25)
        XCTAssertEqual(three.frequency[.chest], 1.5)
    }

    func testLowAndHighAndOnceAWeek() {
        let days = [PlannedDay(name: "A", lifts: [lift([(.chest, 1)], sets: 22), lift([(.biceps, 1)], sets: 4)])]
        let result = ProgramAnalysis.analyze(days)
        XCTAssertEqual(result.high.map(\.muscle), [.chest])
        XCTAssertTrue(result.low.contains { $0.muscle == .biceps && $0.sets == 4 })
        XCTAssertTrue(result.low.contains { $0.muscle == .calves && $0.sets == 0 }, "untrained majors are under too")
        XCTAssertFalse(result.low.contains { $0.muscle == .abs || $0.muscle == .frontDelt }, "not judged")
        XCTAssertEqual(Set(result.onceAWeek), [.chest, .biceps])
    }

    func testSessionMinutesCountRestsAndSupersetRounds() {
        let a = lift([(.biceps, 1)], sets: 3, rest: 90)
        let b = lift([(.triceps, 1)], sets: 3, rest: 120)
        // Straight: 6 sets × 45 s + 3 × 90 + 3 × 120 = 900 s = 15 min, plus 5 warm-up = 20.
        XCTAssertEqual(ProgramAnalysis.summarize(PlannedDay(name: "Arms", lifts: [a, b])).minutes, 20)
        // Superset: 6 × 45 + 3 rounds × 120 = 630 s = 10.5 min, plus 5 = 15.5, rounds to 15.
        let superset = ProgramAnalysis.summarize(PlannedDay(name: "Arms", lifts: [a, b], supersetLinks: [a.id]))
        XCTAssertEqual(superset.minutes, 15)
        XCTAssertEqual(superset.sets, 6)
        XCTAssertEqual(ProgramAnalysis.summarize(PlannedDay(name: "Empty", lifts: [])).minutes, 0)
    }

    func testHeadlineSaysWhatMatters() {
        let empty = ProgramAnalysis.analyze([PlannedDay(name: "A", lifts: [])])
        XCTAssertEqual(ProgramAnalysis.headline(empty), "1 day · no exercises yet")
        let thin = ProgramAnalysis.analyze([PlannedDay(name: "A", lifts: [lift([(.chest, 1)], sets: 3, rest: 120)])])
        XCTAssertTrue(ProgramAnalysis.headline(thin).hasPrefix("1 day · about 15 min · 11 of 11 major muscles under 10"),
                      ProgramAnalysis.headline(thin))
    }

    func testSetsNearTheLineKeepADecimal() {
        XCTAssertEqual(ProgramAnalysis.setsText(9.75), "9.8")
        XCTAssertEqual(ProgramAnalysis.setsText(6.75), "7")
        XCTAssertEqual(ProgramAnalysis.setsText(12), "12")
    }

    func testSuggestionsAddJustEnoughSetsToTheLiftOnTheMostDays() {
        let raise = lift([(.sideDelt, 1)], sets: 3)
        let otherRaise = lift([(.sideDelt, 1)], sets: 3)
        let press = lift([(.frontDelt, 1), (.sideDelt, 0.5)], sets: 3)
        // `raise` is on two days, `otherRaise` on one: a set of `raise` counts twice a week.
        let days = [PlannedDay(name: "A", lifts: [press, raise]), PlannedDay(name: "B", lifts: [raise, otherRaise])]
        // Side delts: 1.5 + 3 + 3 + 3 = 10.5, already fine; take `otherRaise` away to drop them.
        XCTAssertTrue(ProgramAnalysis.suggestions(days).allSatisfy { !$0.changes.contains { $0.muscle == .sideDelt } })
        let short = [PlannedDay(name: "A", lifts: [press, raise]), PlannedDay(name: "B", lifts: [raise])]
        let suggestions = ProgramAnalysis.suggestions(short)
        let forRaise = suggestions.first { $0.liftID == raise.id }
        XCTAssertNotNil(forRaise, "the raise is on both days, so it gains the most per set")
        // 7.5 now; each added set of it is +2 a week, so two sets reach 11.5.
        XCTAssertEqual(forRaise?.fromSets, 3)
        XCTAssertEqual(forRaise?.toSets, 5)
        XCTAssertEqual(forRaise?.changes, [.init(muscle: .sideDelt, from: 7.5, to: 11.5)])
        XCTAssertNil(suggestions.first { $0.liftID == press.id }, "side delts are secondary on the press")
    }

    func testNoSuggestionPastFiveSetsOrWithoutAPrimaryLift() {
        let curl = lift([(.biceps, 1)], sets: 5)
        let row = lift([(.upperBack, 1), (.biceps, 0.5)], sets: 3)
        let suggestions = ProgramAnalysis.suggestions([PlannedDay(name: "A", lifts: [curl, row])])
        XCTAssertNil(suggestions.first { $0.liftID == curl.id }, "already at five sets")
        XCTAssertNil(suggestions.first { $0.changes.contains { $0.muscle == .biceps } })
        XCTAssertNil(suggestions.first { $0.changes.contains { $0.muscle == .calves } }, "nothing trains calves: needs an exercise")
    }
}
