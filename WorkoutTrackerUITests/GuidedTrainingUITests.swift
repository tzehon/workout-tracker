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
        XCTAssertTrue(app.buttons["startGuide"].waitForExistence(timeout: 10))
        app.buttons["startGuide"].tap()
        XCTAssertTrue(app.buttons["guidePause"].waitForExistence(timeout: 10))
        app.buttons["guidePause"].tap()
        XCTAssertTrue(app.buttons["guidePause"].wait(for: \.label, toEqual: "Resume", timeout: 10))
        app.buttons["guideNext"].tap()
        XCTAssertTrue(app.staticTexts["guideCurrentMove"].wait(for: \.label, toEqual: "Arm circles", timeout: 10))
        app.buttons["guideVideo"].tap()
        XCTAssertTrue(app.buttons["watchDemo"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["guideFinish"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        app.buttons["guideFinish"].tap()
        XCTAssertTrue(app.buttons["guideSave"].waitForExistence(timeout: 10))
        app.buttons["guideSave"].tap()
        XCTAssertTrue(app.tabBars.buttons["History"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.staticTexts["Bullbar + Dips"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts["weekProgress"].wait(for: \.label, toEqual: "0 of 4 done", timeout: 10))
    }
}
