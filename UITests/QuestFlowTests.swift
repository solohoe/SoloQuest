import XCTest

final class QuestFlowTests: XCTestCase {
    func testCreateAndCompleteDailyQuest() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()

        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        app.tabBars.buttons["Quests"].tap()
        app.buttons["New quest"].tap()

        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Read one page")
        app.navigationBars.buttons["Save"].tap()

        let row = app.staticTexts["Read one page"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["Complete quest"].tap()
        XCTAssertTrue(app.buttons["Reopen quest"].waitForExistence(timeout: 5))
    }
}
