import XCTest

/// Walks through the everyday flows on Home, Tasks and Study and captures each screen for review.
final class ProductivityFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
    }

    private func capture(_ name: String) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle")], timeout: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let entry = field.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        entry.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { entry.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText(text + "\n")
    }

    func testHomeQuickAddCompleteAndStudy() {
        capture("01-home-empty")
        type("Read chapter three", into: app.textFields["Add a task"])
        type("Email the landlord", into: app.textFields["Add a task"])
        XCTAssertTrue(app.staticTexts["Read chapter three"].waitForExistence(timeout: 5))
        let close = app.buttons["Close keyboard"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture("02-home-tasks")

        let complete = app.buttons["Complete Read chapter three"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()
        let showCompleted = app.buttons["Show completed (1)"]
        XCTAssertTrue(showCompleted.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Complete Email the landlord"].exists)
        capture("03-home-after-complete")

        let start = app.buttons["25 min"]
        if !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        capture("04-home-study-running")

        app.tabBars.buttons["Study"].tap()
        let stop = app.buttons["Stop session"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        capture("05-study-running")
        stop.tap()
        XCTAssertTrue(app.buttons["Start 25-minute focus"].waitForExistence(timeout: 5))
        capture("06-study-ready")
    }

    func testTasksEditorSettingsAndCharacter() {
        app.tabBars.buttons["Tasks"].tap()
        let newTask = app.navigationBars["Tasks"].buttons["New task"]
        XCTAssertTrue(newTask.waitForExistence(timeout: 5))
        newTask.tap()
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        capture("07-task-editor")
        app.textFields["Title"].typeText("Plan the week")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Plan the week"].waitForExistence(timeout: 5))
        capture("08-tasks")

        app.tabBars.buttons["Home"].tap()
        let settings = app.navigationBars.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("09-settings")
        app.navigationBars["Settings"].buttons["Done"].tap()

        app.tabBars.buttons["Character"].tap()
        XCTAssertTrue(app.navigationBars["Character"].waitForExistence(timeout: 5))
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Render")], timeout: 3)
        capture("10-character")
        app.tabBars.buttons["Skills"].tap()
        capture("11-skills")
    }
}
