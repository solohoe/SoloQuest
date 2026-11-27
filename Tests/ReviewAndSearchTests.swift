import Foundation
import XCTest
@testable import SoloQuest

final class ReviewAndSearchTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        result.firstWeekday = 2
        return result
    }

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(date(value), calendar: calendar) }

    func testWeeklyReviewExcludesExcusedDatesAndComparesEqualElapsedDays() throws {
        var profile = Profile()
        let quest = Quest(title: "Read", start: day(2))
        try profile.questBook.save(quest, today: day(2))
        try profile.questBook.setStatus(.complete, for: quest.id, at: date(2), calendar: calendar)
        try profile.questBook.setStatus(.excused, for: quest.id, at: date(3), calendar: calendar)
        try profile.questBook.setStatus(.complete, for: quest.id, at: date(9), calendar: calendar)
        profile.reconcileGame(now: date(11))
        let review = try XCTUnwrap(profile.periodReview(.weekly, containing: date(11), now: date(11), calendar: calendar))

        XCTAssertEqual(review.current.start, day(9))
        XCTAssertEqual(review.current.end, day(11))
        XCTAssertEqual(review.current.planned, 3)
        XCTAssertEqual(review.current.completed, 1)
        XCTAssertEqual(review.previous.end, day(4))
        XCTAssertEqual(review.previous.planned, 2)
        XCTAssertEqual(review.previous.completed, 1)
        XCTAssertTrue(review.csv().contains("daily_tasks_completed"))
        XCTAssertTrue(review.csv().contains("\r\n"))
    }

    func testReviewTracksFocusAndEscapesSpreadsheetFormulaPrefix() throws {
        var profile = Profile()
        let scope = LifeProfile(name: "=2+2")
        try profile.questBook.saveLifeProfile(scope)
        let project = TaskProject(name: "Planning", lifeProfileID: scope.id, start: day(2), deadline: day(9))
        try profile.questBook.saveProject(project)
        let task = Quest(title: "Organize", start: day(2), lifeProfileID: scope.id, projectID: project.id)
        try profile.questBook.save(task, today: day(2))
        let plan = try profile.taskFocusPlan(for: task.id, mode: .stopwatch, minutes: 25, at: date(10))
        try profile.study.start(plan, at: date(10))
        profile.study.act(.stop, at: date(10).addingTimeInterval(1_800), calendar: calendar)
        let review = try XCTUnwrap(profile.periodReview(.monthly, containing: date(11), scope: scope.id,
                                                       now: date(11), calendar: calendar))
        XCTAssertEqual(review.current.focusSeconds, 1_800)
        XCTAssertEqual(review.current.byProject.first?.id, project.id)
        XCTAssertEqual(review.current.studySeconds, 0)
        XCTAssertEqual(review.current.missed.first?.id, project.id)
        XCTAssertTrue(review.csv().contains("\"'=2+2\""))
    }

    func testSearchScopesAndSavedFiltersRoundTrip() throws {
        var profile = Profile()
        let work = LifeProfile(name: "Work")
        try profile.questBook.saveLifeProfile(work)
        let project = TaskProject(name: "Café plan", lifeProfileID: work.id)
        try profile.questBook.saveProject(project)
        let task = Quest(title: "Check the café", notes: "Vendor details", category: "Planning",
                         start: day(2), lifeProfileID: work.id, projectID: project.id)
        try profile.questBook.save(task, today: day(2))
        let query = WorkspaceQuery(text: "cafe vendor", kind: .tasks, category: "planning", lifeProfileID: work.id)
        XCTAssertEqual(profile.find(query, at: date(2)).tasks.map(\.id), [task.id])
        XCTAssertTrue(profile.find(WorkspaceQuery(text: "vendor", kind: .projects)).projects.isEmpty)
        XCTAssertTrue(profile.questBook.saveSearch(title: "Vendor", query: query))
        XCTAssertTrue(profile.questBook.saveSearch(title: "vendor", query: query))
        XCTAssertEqual(profile.questBook.searchPresets?.count, 1)
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.searchPresets?.first?.query, query)
    }
}
