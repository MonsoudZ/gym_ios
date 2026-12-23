import XCTest

/// A tour of the main screens on the demo history, each kept as a screenshot in the test results
/// (CI exports them to the `screenshots` folder of its artifact). It asserts nothing about the
/// screens: it exists so a change to the look of the app can be checked without a Mac. A screen it
/// cannot reach is skipped rather than failed, so a renamed button costs a picture, not the build.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    private func launch(largeText: Bool = false) {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        if largeText {
            // The third of the five accessibility sizes: where fixed widths and three-column rows break.
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
    }

    @MainActor
    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func tab(_ name: String) {
        let item = app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
        item.tap()
    }

    /// Opens a page of the Settings hub, unless the tab is already showing it.
    @MainActor
    private func openSettingsPage(_ title: String) {
        tab("Settings")
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        if link.waitForExistence(timeout: 2) { link.tap() }
    }

    /// Screenshots the screen from the top, then after each swipe up until it stops moving.
    @MainActor
    private func shotScrolling(_ name: String, pages: Int = 4) {
        shot("\(name)-1")
        for page in 2...pages {
            let before = app.screenshot().pngRepresentation
            app.swipeUp()
            if app.screenshot().pngRepresentation == before { break }
            shot("\(name)-\(page)")
        }
    }

    @MainActor
    private func tapIfPresent(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        guard element.waitForExistence(timeout: timeout), element.isHittable else { return false }
        element.tap()
        return true
    }

    @MainActor
    func testToday() {
        launch()
        shotScrolling("01-today")
    }

    @MainActor
    func testWorkout() {
        launch()
        let start = app.buttons["Start workout"].firstMatch
        for _ in 0..<4 where !start.exists { app.swipeUp() }
        guard tapIfPresent(start) else { return }
        _ = app.textFields.firstMatch.waitForExistence(timeout: 5)
        shotScrolling("02-workout")
    }

    @MainActor
    func testProgress() {
        launch()
        tab("Progress")
        shotScrolling("03-progress", pages: 5)

        launch()
        tab("Progress")
        if tapIfPresent(app.buttons["weeklyReviewLink"]) {
            shotScrolling("04-weekly-review")
        }

        launch()
        tab("Progress")
        let block = app.buttons["blockReviewLink"]
        for _ in 0..<3 where !block.exists { app.swipeUp() }
        if tapIfPresent(block) {
            shotScrolling("04b-block-review")
        }

        launch()
        tab("Progress")
        let logCardio = app.buttons["logCardio"]
        for _ in 0..<5 where !logCardio.isHittable { app.swipeUp() }
        if tapIfPresent(logCardio) {
            _ = app.navigationBars["Log cardio"].waitForExistence(timeout: 5)
            shot("05a-log-cardio")
            app.buttons["Cancel"].tap()
        }

        launch()
        tab("Progress")
        let lift = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Barbell Bench Press'")).firstMatch
        for _ in 0..<6 where !lift.exists { app.swipeUp() }
        if tapIfPresent(lift) {
            shotScrolling("05-lift")
        }
    }

    @MainActor
    func testNutrition() {
        launch()
        tab("Nutrition")
        shotScrolling("06-nutrition", pages: 6)

        let measurements = app.buttons.matching(NSPredicate(format: "label CONTAINS 'measurements'")).firstMatch
        for _ in 0..<4 where !measurements.exists { app.swipeUp() }
        if tapIfPresent(measurements) {
            shotScrolling("07-measurements")
        }
    }

    /// A bundled food on the log screen with its detail nutrients, the day's full nutrition once
    /// it is logged, and the "How nutrition works" page.
    @MainActor
    func testFoodDetail() {
        launch()
        tab("Nutrition")
        guard tapIfPresent(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add food'")).firstMatch) else { return }
        let search = app.searchFields.firstMatch
        guard tapIfPresent(search) else { return }
        search.typeText("milk whole")
        guard tapIfPresent(app.staticTexts["Milk, whole"].firstMatch) else { return }
        shotScrolling("15-log-food", pages: 3)
        guard tapIfPresent(app.buttons["Log"]) else { return }

        let full = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Full nutrition'")).firstMatch
        for _ in 0..<4 where !(full.exists && full.isHittable) { app.swipeUp() }
        if tapIfPresent(full) {
            shotScrolling("15-full-nutrition", pages: 3)
            app.navigationBars.buttons.firstMatch.tap()
        }

        let guide = app.buttons.matching(NSPredicate(format: "label CONTAINS 'How nutrition works'")).firstMatch
        for _ in 0..<8 where !(guide.exists && guide.isHittable) { app.swipeUp() }
        if tapIfPresent(guide) {
            shotScrolling("15-nutrition-guide", pages: 6)
        }
    }

    /// The screens with typed numbers and side-by-side values, at a large accessibility text size.
    @MainActor
    func testLargeText() {
        launch(largeText: true)
        shotScrolling("09-large-today", pages: 6)

        launch(largeText: true)
        let start = app.buttons["Start workout"].firstMatch
        for _ in 0..<10 where !start.exists { app.swipeUp() }
        if tapIfPresent(start) {
            _ = app.textFields.firstMatch.waitForExistence(timeout: 5)
            shotScrolling("10-large-workout", pages: 3)
        }

        launch(largeText: true)
        tab("Progress")
        shotScrolling("11-large-progress", pages: 5)

        launch(largeText: true)
        tab("Nutrition")
        shotScrolling("12-large-nutrition", pages: 6)
        let measurements = app.buttons.matching(NSPredicate(format: "label CONTAINS 'measurements'")).firstMatch
        for _ in 0..<6 where !measurements.exists { app.swipeUp() }
        if tapIfPresent(measurements) {
            shotScrolling("13-large-measurements", pages: 3)
        }

        launch(largeText: true)
        tab("Settings")
        shotScrolling("14-large-settings", pages: 4)
        openSettingsPage("Goal and nutrition")
        shotScrolling("14-large-settings-goal", pages: 3)
    }

    @MainActor
    func testSettings() {
        launch()
        tab("Settings")
        shotScrolling("08-settings", pages: 3)
        for (page, name) in [("Training", "training"), ("Goal and nutrition", "goal"),
                             ("Profile", "profile"), ("Data and backup", "data")] {
            openSettingsPage(page)
            shot("08-settings-\(name)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        // The active program, with what it adds up to worked out live.
        tab("Settings")
        if tapIfPresent(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit '")).firstMatch) {
            shotScrolling("09-program", pages: 3)
        }
    }
}
