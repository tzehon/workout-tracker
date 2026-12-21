import XCTest

final class WorkoutFlowUITests: XCTestCase {
    @MainActor
    func testOnlyGuidedTrainingIsOffered() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestReset"]
        app.launch()
        XCTAssertTrue(app.buttons["startGuide"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["guideDay-0"].exists)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        XCTAssertFalse(app.tabBars.buttons["Program"].exists)
        app.openMore()
        XCTAssertFalse(app.buttons["originalToday"].exists)
        XCTAssertFalse(app.buttons["editWorkouts"].exists)
        XCTAssertTrue(app.buttons["openBackup"].exists)
    }

    @MainActor
    func testUnfinishedWorkoutCanStillBeLoggedFromHistory() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestReset", "-UITestUnfinished"]
        app.launch()
        app.openUnfinishedWorkout()
        let firstSet = app.textFields["setField-0-0"]
        XCTAssertTrue(firstSet.waitForExistence(timeout: 10))
        firstSet.tap()
        firstSet.typeText("9")
        app.buttons["finishWorkout"].tap()
        XCTAssertTrue(app.staticTexts["Push 1"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["unfinished-Push 1"].exists)
        app.tabBars.buttons["Train"].tap()
        XCTAssertTrue(app.buttons["startGuide"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testImportedProgressIsCharted() {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestReset"]
        app.launch()
        app.tabBars.buttons["Progress"].tap()
        let row = app.staticTexts["Bulgarian Pushup"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.staticTexts["8, 8, 6"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["6, 6, 3"].exists)
    }
}

extension XCUIApplication {
    @MainActor
    func openMore() {
        let more = tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 15))
        more.tap()
        XCTAssertTrue(buttons["exerciseLibrary"].waitForExistence(timeout: 10))
    }

    @MainActor
    func openUnfinishedWorkout() {
        let history = tabBars.buttons["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 15))
        history.tap()
        let draft = buttons["unfinished-Push 1"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        draft.tap()
    }
}
