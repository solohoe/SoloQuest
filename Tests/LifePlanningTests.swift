import Foundation
import XCTest
@testable import SoloQuest

final class LifePlanningTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return value
    }

    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    func testCaptureProposesSchedulingWithoutCreatingATask() throws {
        var book = QuestBook()
        try book.capture("Study networking for 60 minutes every Monday", at: at(2))
        XCTAssertTrue(book.quests.isEmpty)
        let captured = try XCTUnwrap(book.lifeWorkspace.captures.first)
        let plan = CaptureSuggestion.parse(captured.text, at: at(2), calendar: calendar)
        XCTAssertEqual(plan.title, "Study networking")
        XCTAssertEqual(plan.recurrence, .weekdays)
        XCTAssertEqual(plan.weekday, 2)
        XCTAssertEqual(plan.minutes, 60)
        let day = QuestDay(at(2), calendar: calendar)
        let task = plan.task(period: .daily, profile: nil)
        try book.convertCapture(captured.id, to: task, today: day)
        XCTAssertTrue(book.lifeWorkspace.captures.isEmpty)
        XCTAssertEqual(book.quests.first?.target, 60)
        XCTAssertThrowsError(try book.convertCapture(captured.id, to: task, today: day))
    }

    func testProfilesFilterWithoutSeparatingProgression() throws {
        var profile = Profile()
        let work = LifeProfile(name: "Work", workdays: [2], hideOutsideHours: true)
        let personal = LifeProfile(name: "Personal")
        try profile.questBook.saveLifeProfile(work)
        try profile.questBook.saveLifeProfile(personal)
        let now = at(2)
        let day = QuestDay(now, calendar: calendar)
        var task = Quest()
        task.start = day
        task.title = "Write report"
        task.lifeProfileID = work.id
        try profile.questBook.save(task, today: day)
        let tasks = profile.questBook.visible(.daily, today: day)
        profile.questBook.selectLifeProfile(personal.id)
        XCTAssertTrue(profile.questBook.agenda(tasks, at: now, calendar: calendar).isEmpty)
        profile.questBook.selectLifeProfile(work.id)
        XCTAssertEqual(profile.questBook.agenda(tasks, at: now, calendar: calendar).map(\.id), [task.id])
        XCTAssertTrue(profile.questBook.agenda(tasks, at: at(2, 18), calendar: calendar).isEmpty)
        XCTAssertEqual(profile.questBook.agenda(tasks, at: at(2, 18), showHidden: true, calendar: calendar).count, 1)
        try profile.questBook.setStatus(.complete, for: task.id, at: now, calendar: calendar)
        profile.reconcileGame(now: now)
        let xp = profile.progression.xp
        profile.questBook.selectLifeProfile(personal.id)
        XCTAssertGreaterThan(xp, 0)
        XCTAssertEqual(profile.progression.xp, xp)
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.questBook, profile.questBook)
    }

    func testCapturedNotesAndDatesKeepContext() throws {
        var book = QuestBook()
        let study = LifeProfile(name: "Study")
        try book.saveLifeProfile(study)
        book.selectLifeProfile(study.id)
        try book.capture("Review notes tomorrow", at: at(5))
        let item = try XCTUnwrap(book.lifeWorkspace.captures.first)
        XCTAssertEqual(item.lifeProfileID, study.id)
        let plan = CaptureSuggestion.parse(item.text, at: at(5), calendar: calendar)
        XCTAssertEqual(plan.title, "Review notes")
        XCTAssertEqual(plan.start, QuestDay(at(6), calendar: calendar))
        book.keepCaptureAsNote(item.id)
        XCTAssertEqual(book.lifeWorkspace.captures.first?.note, true)
        XCTAssertTrue(book.quests.isEmpty)
    }
}
