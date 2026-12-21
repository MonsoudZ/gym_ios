import XCTest
@testable import GymTracker

final class SessionReportTests: XCTestCase {
    private let config = ExerciseConfig(repRangeLow: 6, repRangeHigh: 8, increment: 2.5, setCount: 3)
    private func day(_ n: Int) -> Date { Date(timeIntervalSinceReferenceDate: Double(n) * 86_400) }
    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
    private func session(_ n: Int, _ sets: [LoggedSet]) -> SessionResult {
        SessionResult(date: day(n), sets: sets, sessionID: id(n))
    }
    private let kg: (Double) -> String = { "\(ProgressionEngine.format($0)) kg" }

    func testFirstSessionHasNoRecordsAndSaysSo() throws {
        let history = [session(1, [LoggedSet(weight: 80, reps: 8, rpe: 8), LoggedSet(weight: 80, reps: 7, rpe: 9)])]
        let lift = try XCTUnwrap(SessionReport.lift(name: "Bench", config: config, history: history, sessionID: id(1)))
        XCTAssertTrue(lift.isFirstSession)
        XCTAssertTrue(lift.newRecords.isEmpty, "nothing to beat yet")
        XCTAssertNil(lift.previousE1RM)
        XCTAssertEqual(lift.workingSets, 2)
        XCTAssertEqual(lift.tonnage, 80 * 8 + 80 * 7)
        XCTAssertEqual(SessionReport(lifts: [lift]).headline(formatWeight: kg), "First session logged. Every lift has a starting point now.")
    }

    func testHeavierSetBreaksRecordsAgainstEarlierSessions() throws {
        let history = [
            session(1, [LoggedSet(weight: 80, reps: 8, rpe: 8)]),
            session(4, [LoggedSet(weight: 82.5, reps: 8, rpe: 9), LoggedSet(weight: 20, reps: 10, isWarmup: true)]),
        ]
        let lift = try XCTUnwrap(SessionReport.lift(name: "Bench", config: config, history: history, sessionID: id(4)))
        XCTAssertFalse(lift.isFirstSession)
        XCTAssertEqual(Set(lift.newRecords.map(\.kind)), [.e1RM, .weightInRange, .repsAtTopWeight])
        let e1RM = try XCTUnwrap(lift.newRecords.first { $0.kind == .e1RM })
        XCTAssertEqual(e1RM.previous.weight, 80)
        XCTAssertEqual(lift.e1RMChange ?? 0, 2.5 * (1 + 8.0 / 30), accuracy: 1e-9)
        let top = try XCTUnwrap(lift.newRecords.first { $0.kind == .repsAtTopWeight })
        XCTAssertEqual(top.label, "Heaviest weight lifted", "a new top weight is not 'most reps at top weight'")
        XCTAssertEqual(lift.topSet?.weight, 82.5, "warm-ups never count")
    }

    func testEqualingARecordIsNotANewOne() throws {
        let history = [
            session(1, [LoggedSet(weight: 80, reps: 8, rpe: 8)]),
            session(3, [LoggedSet(weight: 80, reps: 8, rpe: 8)]),
        ]
        let lift = try XCTUnwrap(SessionReport.lift(name: "Bench", config: config, history: history, sessionID: id(3)))
        XCTAssertTrue(lift.newRecords.isEmpty)
        XCTAssertEqual(lift.e1RMChange ?? -1, 0, accuracy: 1e-9)
    }

    func testMoreRepsAtTheTopWeightIsARepRecord() throws {
        let history = [
            session(1, [LoggedSet(weight: 100, reps: 3, rpe: 9)]),
            session(2, [LoggedSet(weight: 100, reps: 5, rpe: 9)]),
        ]
        let lift = try XCTUnwrap(SessionReport.lift(name: "Squat", config: ExerciseConfig(repRangeLow: 3, repRangeHigh: 5, increment: 5, setCount: 3),
                                                     history: history, sessionID: id(2)))
        let reps = try XCTUnwrap(lift.newRecords.first { $0.kind == .repsAtTopWeight })
        XCTAssertEqual(reps.label, RecordKind.repsAtTopWeight.label)
        XCTAssertEqual(reps.text(formatWeight: kg), "100 kg × 5 (was 100 kg × 3)")
    }

    func testLaterSessionsDoNotCountAsEarlier() throws {
        // Reviewing an older session: a heavier set logged after it is not something it had to beat.
        let history = [
            session(1, [LoggedSet(weight: 80, reps: 8, rpe: 8)]),
            session(2, [LoggedSet(weight: 85, reps: 8, rpe: 8)]),
            session(9, [LoggedSet(weight: 100, reps: 8, rpe: 8)]),
        ]
        let lift = try XCTUnwrap(SessionReport.lift(name: "Bench", config: config, history: history, sessionID: id(2)))
        XCTAssertTrue(lift.newRecords.contains { $0.kind == .e1RM })
        XCTAssertEqual(lift.previousE1RM ?? 0, 80 * (1 + 8.0 / 30), accuracy: 1e-9)
    }

    func testHeadlineLeadsWithRecordsThenProgress() throws {
        let progressed = LiftReport(name: "Row", verdict: .progressed, workingSets: 3, tonnage: 0, topSet: nil,
                                    e1RM: nil, previousE1RM: nil, newRecords: [], isFirstSession: false)
        let held = LiftReport(name: "Curl", verdict: .held, workingSets: 3, tonnage: 0, topSet: nil,
                              e1RM: nil, previousE1RM: nil, newRecords: [], isFirstSession: false)
        let missed = LiftReport(name: "Press", verdict: .failed, workingSets: 3, tonnage: 0, topSet: nil,
                                e1RM: nil, previousE1RM: nil, newRecords: [], isFirstSession: false)
        XCTAssertEqual(SessionReport(lifts: [progressed, held]).headline(formatWeight: kg), "1 of 2 lifts progressed. They go up next time.")
        XCTAssertEqual(SessionReport(lifts: [progressed]).headline(formatWeight: kg), "Every lift hit the top of its range. Loads go up next time.")
        XCTAssertEqual(SessionReport(lifts: [held]).headline(formatWeight: kg), "Weights held. Chase the top of the range next time.")
        XCTAssertEqual(SessionReport(lifts: [held, missed]).headline(formatWeight: kg), "1 of 2 lifts missed the range. Same weight next time for those.")

        let history = [session(1, [LoggedSet(weight: 80, reps: 8, rpe: 8)]), session(2, [LoggedSet(weight: 90, reps: 6, rpe: 9)])]
        let record = try XCTUnwrap(SessionReport.lift(name: "Bench", config: config, history: history, sessionID: id(2)))
        let report = SessionReport(lifts: [record, held])
        XCTAssertEqual(report.headline(formatWeight: kg), "3 personal records. Bench estimated 1RM up to 108 kg.")
        XCTAssertEqual(report.records.count, 3)
    }

    func testUnknownSessionGivesNoReport() {
        XCTAssertNil(SessionReport.lift(name: "Bench", config: config, history: [session(1, [LoggedSet(weight: 80, reps: 8)])], sessionID: id(5)))
    }
}
