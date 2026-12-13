import XCTest

final class GuidedTrainingUITests: XCTestCase {
    @MainActor
    func testGuidedSessionDoesNotAdvanceToday() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestReset"]
        app.launch()
        continueAfterFailure = false
        XCTAssertTrue(app.tabBars.buttons["Train"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Train"].tap()
        XCTAssertTrue(app.buttons["startGuide"].waitForExistence(timeout: 5))
        app.buttons["startGuide"].tap()
        XCTAssertTrue(app.buttons["guidePause"].waitForExistence(timeout: 5))
        app.buttons["guidePause"].tap()
        XCTAssertEqual(app.buttons["guidePause"].label, "Resume")
        app.buttons["guideNext"].tap()
        XCTAssertEqual(app.staticTexts["guideCurrentMove"].label, "Arm circles")
        app.buttons["guideVideo"].tap()
        XCTAssertTrue(app.buttons["watchDemo"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["guideFinish"].tap()
        XCTAssertTrue(app.buttons["guideSave"].waitForExistence(timeout: 5))
        app.buttons["guideSave"].tap()
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Bullbar + Dips"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        XCTAssertEqual(app.staticTexts["weekProgress"].label, "0 of 4 done")
    }
}
