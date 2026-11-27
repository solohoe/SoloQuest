import Foundation
import XCTest
@testable import SoloQuest

final class PriorityAndForecastTests: XCTestCase {
    private var calendar: Calendar { QuestDay.calendar }

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(date(value), calendar: calendar) }

    func testRecommendationsExplainTimeAndBlockDependencies() throws {
        var book = QuestBook()
        let project = TaskProject(name: "Home", start: day(1), deadline: day(3), priority: .high)
        try book.saveProject(project)
        let quick = Quest(title: "Measure", priorityLevel: .high, start: day(1), projectID: project.id,
                          estimatedMinutes: 15)
        let blocked = Quest(title: "Order supplies", priorityLevel: .critical, start: day(1),
                            projectID: project.id, prerequisiteIDs: [quick.id], estimatedMinutes: 10)
        let long = Quest(title: "Read", start: day(1), estimatedMinutes: 120)
        for task in [quick, blocked, long] { try book.save(task, today: day(1)) }
        book.priorityPreferences = PriorityPreferences(availableMinutes: 20, energy: .low)
        let rows = book.recommendations(at: date(2), calendar: calendar)
        XCTAssertEqual(rows.first?.id, quick.id)
        XCTAssertEqual(rows.first?.quadrant, .urgentImportant)
        XCTAssertTrue(rows.first?.reasons.contains("Fits your available time") == true)
        XCTAssertTrue(rows.first?.reasons.contains("Short task for a low-energy day") == true)
        XCTAssertTrue(rows.first(where: { $0.id == blocked.id })?.blocked == true)
        XCTAssertTrue(rows.first(where: { $0.id == long.id })?.reasons.contains("Over your time budget") == true)
    }

    func testForecastUsesRecentChangesAndHandlesCorrections() throws {
        var book = QuestBook()
        let goal = Quest(title: "Read 100 pages", period: .monthly, start: day(1), deadline: day(14),
                         measure: .number, target: 100, unit: "pages")
        try book.save(goal, today: day(1))
        let empty = try XCTUnwrap(book.forecast(for: goal, on: day(7), calendar: calendar))
        XCTAssertEqual(empty.status, .moreData)
        XCTAssertNil(empty.recentDaily)
        try book.setAmount(70, for: goal.id, at: date(7), calendar: calendar)
        let first = try XCTUnwrap(book.forecast(for: goal, on: day(7), calendar: calendar))
        XCTAssertEqual(first.recentDaily, 10)
        XCTAssertEqual(first.remaining, 30)
        XCTAssertEqual(first.estimatedDate, day(10))
        XCTAssertEqual(first.status, .ahead)
        try book.setAmount(25, for: goal.id, at: date(7), calendar: calendar)
        let corrected = try XCTUnwrap(book.forecast(for: goal, on: day(7), calendar: calendar))
        XCTAssertEqual(corrected.status, .behind)
        XCTAssertEqual(corrected.current, 25)
        try book.setAmount(100, for: goal.id, at: date(8), calendar: calendar)
        XCTAssertEqual(book.forecast(for: goal, on: day(8), calendar: calendar)?.status, .completed)
    }

    func testForecastReflectsReversedLinkedTaskCredit() throws {
        var book = QuestBook()
        let goal = Quest(title: "Ten workouts", period: .monthly, start: day(1), deadline: day(14),
                         measure: .number, target: 10)
        let task = Quest(title: "Workout", start: day(1), parentID: goal.id, parentCredit: 2)
        try book.save(goal, today: day(1))
        try book.save(task, today: day(1))
        try book.setStatus(.complete, for: task.id, at: date(2), calendar: calendar)
        XCTAssertEqual(book.forecast(for: goal, on: day(2), calendar: calendar)?.recentDaily, 1)
        try book.setStatus(.open, for: task.id, at: date(2), calendar: calendar)
        let forecast = try XCTUnwrap(book.forecast(for: goal, on: day(2), calendar: calendar))
        XCTAssertEqual(forecast.current, 0)
        XCTAssertNil(forecast.recentDaily)
        XCTAssertEqual(forecast.daysLeft, 12)
    }
}
