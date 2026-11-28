import XCTest

final class QuestFlowTests: XCTestCase {
    func testCreateAndCompleteDailyTask() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()

        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        app.tabBars.buttons["Tasks"].tap()
        let newTask = app.navigationBars["Tasks"].buttons["New task"]
        XCTAssertTrue(newTask.waitForExistence(timeout: 5))
        newTask.tap()

        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let titleEntry = title.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5))
        let keyboard = app.keyboards.firstMatch
        titleEntry.tap()
        if !keyboard.waitForExistence(timeout: 3) { titleEntry.tap() }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The title field should open the keyboard")
        title.typeText("Read one page")
        app.navigationBars.buttons["Save"].tap()

        let row = app.staticTexts["Read one page"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["Complete task"].tap()
        XCTAssertTrue(app.buttons["Reopen task"].waitForExistence(timeout: 5))
    }
}
