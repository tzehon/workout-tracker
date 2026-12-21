import XCTest

/// The exercise library in the More tab.
final class LibraryUITests: XCTestCase {
    var app: XCUIApplication!

    @MainActor
    func launchApp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITestReset"]
        app.launch()
        app.openMore()
    }

    @MainActor
    func testRenamePersistsInLibrary() {
        launchApp()
        app.buttons["exerciseLibrary"].tap()
        let row = app.buttons["libraryRow-Chest Fly"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let name = app.textFields["libraryName"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Ring Fly")
        XCTAssertEqual(name.value as? String, "Ring Fly")
        app.buttons["dismissKeyboard"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Exercise Library"].waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Ring Fly")
        XCTAssertTrue(app.buttons["libraryRow-Ring Fly"].waitForExistence(timeout: 10))
    }

    /// Multi-line fields use Return for new lines, so the keyboard needs its own close button.
    @MainActor
    func testKeyboardCanBeHidden() {
        launchApp()
        app.buttons["exerciseLibrary"].tap()
        let row = app.buttons["libraryRow-Chest Fly"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let cue = app.descendants(matching: .any)["libraryCue"].firstMatch
        XCTAssertTrue(cue.waitForExistence(timeout: 3))
        cue.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))

        app.buttons["dismissKeyboard"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
    }
}
