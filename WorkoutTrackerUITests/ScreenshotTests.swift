import XCTest

/// Captures key screens as PNGs. Skipped unless SCREENSHOT_DIR is set
/// (run via `make screenshots`, which passes TEST_RUNNER_SCREENSHOT_DIR).
final class ScreenshotTests: XCTestCase {
    @MainActor
    func testCaptureScreens() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("Set SCREENSHOT_DIR to capture screenshots")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-UITestReset"]
        app.launch()

        func shot(_ name: String) {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        }

        XCTAssertTrue(app.buttons["startGuide"].waitForExistence(timeout: 15))
        shot("1-train")
        app.buttons["startGuide"].tap()
        XCTAssertTrue(app.buttons["guidePause"].waitForExistence(timeout: 10))
        app.buttons["guidePause"].tap()
        shot("2-timer")
        app.buttons["guideFinish"].tap()
        XCTAssertTrue(app.buttons["guideSave"].waitForExistence(timeout: 10))
        shot("3-review")
        app.buttons["guideSave"].tap()
        XCTAssertTrue(app.tabBars.buttons["History"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        app.tabBars.buttons["History"].tap()
        sleep(1)
        shot("4-history")

        app.tabBars.buttons["Progress"].tap()
        app.staticTexts["Bulgarian Pushup"].tap()
        sleep(1)
        shot("5-progress")

        app.openMore()
        shot("6-more")
        app.buttons["exerciseLibrary"].tap()
        sleep(1)
        shot("6b-library")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["appearancePicker"].tap()
        XCTAssertTrue(app.buttons["Dark"].waitForExistence(timeout: 3))
        shot("7-appearance-menu")
        app.buttons["Dark"].tap()
        sleep(1)
        shot("8-dark-override")
    }
}
