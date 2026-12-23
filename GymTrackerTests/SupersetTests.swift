import XCTest
@testable import GymTracker

final class SupersetTests: XCTestCase {
    // Bench, row (superset), squat alone, curl + pushdown + raise (three-way).
    let order = ["bench", "row", "squat", "curl", "pushdown", "raise"]
    let links: Set<String> = ["bench", "curl", "pushdown"]

    func testLinksCutTheDayIntoGroups() {
        XCTAssertEqual(Superset.groups(order: order, links: links),
                       [["bench", "row"], ["squat"], ["curl", "pushdown", "raise"]])
        XCTAssertEqual(Superset.groups(order: order, links: []), order.map { [$0] })
        XCTAssertEqual(Superset.groups(order: ["a", "b"], links: ["b"]), [["a"], ["b"]], "a link on the last joins nothing")
    }

    func testLabelsLetterSupersetsOnly() {
        let labels = Superset.labels(order: order, links: links)
        XCTAssertEqual(labels["bench"], "A1")
        XCTAssertEqual(labels["row"], "A2")
        XCTAssertNil(labels["squat"])
        XCTAssertEqual(labels["curl"], "B1")
        XCTAssertEqual(labels["raise"], "B3")
        XCTAssertEqual(Superset.labels(order: ["squat", "curl", "pushdown"], links: ["curl"])["curl"], "A1",
                       "the first superset is A even when it isn't first in the day")
    }

    func testOnlyTheLastOfARoundRests() {
        XCTAssertFalse(Superset.restsAfter("bench", order: order, links: links))
        XCTAssertTrue(Superset.restsAfter("row", order: order, links: links))
        XCTAssertTrue(Superset.restsAfter("squat", order: order, links: links))
        XCTAssertFalse(Superset.restsAfter("pushdown", order: order, links: links))
    }

    func testNextGoesRoundTheGroup() {
        XCTAssertEqual(Superset.next(after: "bench", order: order, links: links), "row")
        XCTAssertEqual(Superset.next(after: "row", order: order, links: links), "bench")
        XCTAssertEqual(Superset.next(after: "raise", order: order, links: links), "curl")
        XCTAssertNil(Superset.next(after: "squat", order: order, links: links))
    }

    func testRoundRestIsTheLongest() {
        XCTAssertEqual(Superset.restSeconds([90, 120, 60]), 120)
        XCTAssertEqual(Superset.restSeconds([]), 0)
    }

    func testLinkingAndRemoving() {
        XCTAssertEqual(Superset.toggledLink("squat", in: ["bench"]), ["bench", "squat"])
        XCTAssertEqual(Superset.toggledLink("bench", in: ["bench", "squat"]), ["squat"])
        // Taking the middle of the three-way out drops its link and the one into it: curl and
        // raise are then on their own.
        let removed = Superset.removing("pushdown", order: order, links: Array(links))
        XCTAssertEqual(Set(removed), ["bench"])
        XCTAssertEqual(Set(Superset.removing("bench", order: order, links: Array(links))), ["curl", "pushdown"])
    }

    func testAnExerciseLeavingTakesItsLinksWithIt() {
        // Row skipped outright: left as it was, bench's link would now join it to squat. Taking
        // row's links out first (as skipping does) leaves bench on its own.
        let withoutRow = order.filter { $0 != "row" }
        XCTAssertEqual(Superset.groups(order: withoutRow, links: links).first, ["bench", "squat"])
        let cleaned = Set(Superset.removing("row", order: order, links: Array(links)))
        XCTAssertEqual(Superset.groups(order: withoutRow, links: cleaned).first, ["bench"])
    }
}
