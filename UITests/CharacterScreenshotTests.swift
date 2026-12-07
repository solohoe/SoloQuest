import XCTest

/// Captures the 3D character presets so their appearance can be reviewed from CI artifacts.
final class CharacterScreenshotTests: XCTestCase {
    func testCaptureCharacterGallery() {
        let app = XCUIApplication()
        app.launchArguments += ["--ui-testing", "--character-gallery"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Character gallery"].waitForExistence(timeout: 15))
        for (name, delay) in [("character-gallery-1", 4.0), ("character-gallery-2", 0.7)] {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Render")], timeout: delay)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// Pets at every stage, bosses before and after defeat, and character faces with each expression.
    func testCaptureCreatureGalleries() {
        for (argument, title, name) in [("--creature-gallery", "Pet gallery", "pet-gallery"),
                                        ("--boss-gallery", "Boss gallery", "boss-gallery"),
                                        ("--face-gallery", "Face gallery", "face-gallery")] {
            let app = XCUIApplication()
            app.launchArguments += ["--ui-testing", argument]
            app.launch()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 15))
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Render")], timeout: 4)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }
}
