import XCTest

final class ContinuityUITests: XCTestCase {
    @MainActor
    func testBackupToolsAndLibraryDuringTimer() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launchArguments = ["-UITestReset"]
        app.launch()
        XCTAssertTrue(app.buttons["todayOptions"].waitForExistence(timeout: 10))
        app.buttons["todayOptions"].tap()
        XCTAssertTrue(app.buttons["openBackup"].waitForExistence(timeout: 5))
        app.buttons["openBackup"].tap()
        XCTAssertTrue(app.buttons["saveBackup"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["chooseBackup"].exists)
        app.buttons["backupDone"].tap()
        XCTAssertTrue(app.tabBars.buttons["Train"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Train"].tap()
        app.buttons["startGuide"].tap()
        XCTAssertTrue(app.buttons["guidePause"].waitForExistence(timeout: 5))
        app.buttons["guidePause"].tap()
        // Step past the five warm-up intervals to the first Bullbar set.
        for _ in 0..<5 { app.buttons["guideNext"].tap() }
        app.buttons["guideVideo"].tap()
        XCTAssertTrue(app.buttons["guideLibrary"].waitForExistence(timeout: 5))
        app.buttons["guideLibrary"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Bulgarian Pushup")
        let match = app.buttons["libraryPickerRow-Bulgarian Pushup"]
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        XCTAssertTrue(app.buttons["guideSwapOnce"].waitForExistence(timeout: 5))
        app.buttons["guideSwapOnce"].tap()
        XCTAssertTrue(app.buttons["guidePause"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["guideCurrentMove"].label, "Bulgarian Pushup")
        XCTAssertEqual(app.buttons["guidePause"].label, "Resume")
    }
}
