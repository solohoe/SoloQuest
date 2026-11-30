import XCTest

/// Opens every screen with a populated sample profile, checks the app keeps running, and captures each screen.
final class ScreenCrawlTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments += ["--ui-testing", "--ui-sample-data"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
    }

    private func pause(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Settle")], timeout: seconds)
    }

    private func capture(_ name: String, settle: TimeInterval = 1) {
        pause(settle)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func element(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    /// Scrolls until the labelled control is visible, opens it, confirms the app is still running and captures it.
    @discardableResult
    private func open(_ label: String, settle: TimeInterval = 1, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let target = element(label)
        var attempts = 0
        while !(target.exists && target.isHittable) && attempts < 16 {
            if attempts < 6 { app.swipeUp() } else { app.swipeDown() }
            attempts += 1
        }
        guard target.exists && target.isHittable else {
            XCTFail("Couldn't find \(label)", file: file, line: line)
            return false
        }
        target.tap()
        XCTAssertEqual(app.state, .runningForeground, "The app stopped after opening \(label)", file: file, line: line)
        capture(label, settle: settle)
        return true
    }

    /// Taps the system back button, which UIKit identifies as BackButton, so toolbar buttons are never mistaken for it.
    private func back() {
        let named = app.navigationBars.buttons.matching(identifier: "BackButton").firstMatch
        let button = named.exists ? named : app.navigationBars.firstMatch.buttons.firstMatch
        if button.exists { button.tap() }
        pause(0.6)
    }

    private func visit(_ labels: [String], settle: TimeInterval = 1) {
        for label in labels where open(label, settle: settle) { back() }
    }

    private func tab(_ name: String) {
        app.tabBars.buttons[name].tap()
        capture("tab-" + name)
    }

    func testEveryProductivityScreenOpens() {
        capture("tab-Home")
        app.swipeUp()
        capture("tab-Home-lower")
        app.swipeDown()
        visit(["Morning briefing", "Evening review"])
        if element("Plan your week").exists { visit(["Plan your week"]) }

        tab("Tasks")
        for period in ["Weekly", "Monthly", "Yearly", "Daily"] {
            app.buttons[period].firstMatch.tap()
            capture("tasks-" + period)
        }
        visit(["Inbox", "Calendar", "Projects", "Routines"])
        if open("Projects") {
            visit(["Network+ certification"])
            back()
        }
        visit(["Study networking", "Pack for the trip"])
        // Meditate is already done today, so it sits in the collapsed completed list.
        if open("Show completed") { visit(["Meditate"]) }
        let more = ["Plan your week", "What to work on", "Morning briefing", "Evening review", "Copy a day or week",
                    "Upcoming schedule", "Search", "Life profiles", "Period review", "Task history"]
        for item in more {
            app.navigationBars["Tasks"].buttons["More"].tap()
            pause(0.5)
            let entry = app.buttons[item].firstMatch
            if entry.waitForExistence(timeout: 3) {
                entry.tap()
                XCTAssertEqual(app.state, .runningForeground, "The app stopped after opening \(item)")
                capture("more-" + item)
                back()
            } else {
                XCTFail("Missing More menu item \(item)")
                app.tap()
            }
        }

        // Swipe to delete a task, confirm, and check it is gone.
        app.tabBars.buttons["Tasks"].tap()
        pause(0.6)
        let dentist = element("Dentist appointment")
        var scrolls = 0
        while !(dentist.exists && dentist.isHittable) && scrolls < 6 { app.swipeUp(); scrolls += 1 }
        if dentist.exists && dentist.isHittable {
            dentist.swipeLeft()
            let delete = app.buttons["Delete"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 3), "No Delete swipe action")
            delete.tap()
            capture("delete-confirm")
            let confirm = app.buttons["Delete task"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 3), "No delete confirmation")
            confirm.tap()
            XCTAssertTrue(element("Dentist appointment").waitForNonExistence(timeout: 5), "The deleted task is still listed")
            capture("after-delete")
        } else {
            XCTFail("Couldn't find Dentist appointment")
        }

        tab("Study")
        visit(["Session history", "Analytics", "Log a session manually", "Subjects, goals and rewards"])
        // The exam row is the button whose label includes its daily pace.
        let exam = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "min/day")).firstMatch
        var tries = 0
        while !(exam.exists && exam.isHittable) && tries < 6 { app.swipeUp(); tries += 1 }
        if exam.exists && exam.isHittable {
            exam.tap()
            capture("exam-editor")
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 5), "The exam editor didn't open")
            cancel.tap()
            pause(0.5)
        } else {
            XCTFail("Couldn't find the Network+ exam")
        }
        if open("Add exam or certification") {
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 5), "The new exam editor didn't open")
            if cancel.exists { cancel.tap() }
            pause(0.5)
        }

        tab("Skills")
        visit(["Knowledge", "Discipline"])
    }

    func testEveryCharacterAndSettingsScreenOpens() {
        tab("Character")
        capture("character-rendered", settle: 3)
        visit(["Appearance", "Equipment", "Inventory", "Shop", "Companions", "Your home", "Dungeons", "Boss battles",
               "Adventure world", "Seasons", "Achievements", "Personal records", "Collection log", "Real-life rewards",
               "Prestige"], settle: 2)

        tab("Home")
        app.navigationBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("settings")
        visit(["Life profiles", "Progression settings", "Notifications", "Calendar and Reminders",
               "Unfinished task settings", "Backup and restore"])
        app.navigationBars["Settings"].buttons["Done"].tap()
        XCTAssertEqual(app.state, .runningForeground)
    }
}
