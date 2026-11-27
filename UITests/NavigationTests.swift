import XCTest

final class NavigationTests: XCTestCase {
    func testSkipOnboardingAndNavigate() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()

        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.staticTexts["Welcome, Adventurer"].waitForExistence(timeout: 5))

        let tabs = app.tabBars.firstMatch
        for title in ["Quests", "Skills", "Study", "Character", "Home"] {
            let tab = tabs.buttons[title]
            XCTAssertTrue(tab.exists, "Missing \(title) tab")
            tab.tap()
            XCTAssertTrue(tab.isSelected)
        }

        tabs.buttons["Study"].tap()
        app.buttons["Start 25-minute focus"].tap()
        XCTAssertTrue(app.buttons["Stop session"].waitForExistence(timeout: 5))
        app.buttons["Stop session"].tap()
        XCTAssertTrue(app.buttons["Start 25-minute focus"].waitForExistence(timeout: 5))
    }
}
