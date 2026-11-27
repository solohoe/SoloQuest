import Foundation
import XCTest
@testable import SoloQuest

final class QuestBookTests: XCTestCase {
    private func calendar(_ zone: String = "America/Los_Angeles") -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: zone)!
        return result
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testDailyResetAndScheduleEditsPreserveHistoryAcrossDST() throws {
        let calendar = calendar()
        let first = date(2026, 3, 7)
        let next = date(2026, 3, 8)
        let twoDays = date(2026, 3, 9)
        var quest = Quest()
        quest.title = "Walk"
        quest.start = QuestDay(first, calendar: calendar)
        quest.recurrence = .interval
        var book = QuestBook()
        try book.save(quest, today: quest.start)
        try book.setStatus(.complete, for: quest.id, at: first, calendar: calendar)
        let original = try XCTUnwrap(book.quests.first)
        XCTAssertFalse(original.isScheduled(on: QuestDay(next, calendar: calendar), calendar: calendar))
        XCTAssertTrue(original.isScheduled(on: QuestDay(twoDays, calendar: calendar), calendar: calendar))
        XCTAssertNil(book.record(for: original, on: QuestDay(twoDays, calendar: calendar)))

        quest.title = "Walk outside"
        quest.paused = true
        try book.save(quest, today: QuestDay(twoDays, calendar: calendar))
        let edited = try XCTUnwrap(book.quests.first)
        XCTAssertTrue(edited.isScheduled(on: quest.start, calendar: calendar))
        XCTAssertFalse(edited.isScheduled(on: QuestDay(twoDays, calendar: calendar), calendar: calendar))
        XCTAssertEqual(book.record(for: edited, on: quest.start)?.title, "Walk")
        XCTAssertEqual(book.record(for: edited, on: quest.start)?.status, .complete)
    }

    func testLeapYearWeekdaysAndOverdueGoalsStayVisible() throws {
        let calendar = calendar()
        let leapDay = QuestDay(date(2028, 2, 29), calendar: calendar)
        let later = QuestDay(date(2029, 1, 2), calendar: calendar)
        var daily = Quest()
        daily.start = leapDay
        daily.title = "Read"
        daily.recurrence = .weekdays
        daily.weekdays = [3]
        var book = QuestBook()
        try book.save(daily, today: leapDay)
        XCTAssertTrue(try XCTUnwrap(book.quests.first).isScheduled(on: leapDay, calendar: calendar))
        for period in [QuestPeriod.monthly, .yearly] {
            var goal = Quest()
            goal.period = period
            goal.start = leapDay
            goal.deadline = leapDay
            goal.title = period.title
            try book.save(goal, today: leapDay)
            XCTAssertEqual(book.visible(period, today: later).map(\.id), [goal.id])
            XCTAssertGreaterThan(try XCTUnwrap(leapDay.distance(to: later, calendar: calendar)), 0)
        }
        let nearMidnight = date(2028, 2, 29, hour: 23)
        XCTAssertNotEqual(QuestDay(nearMidnight, calendar: calendar),
                          QuestDay(nearMidnight, calendar: self.calendar("Asia/Tokyo")))
    }

    func testLinkedProgressAndReversalReconcileParent() throws {
        let now = date(2026, 11, 27)
        let calendar = calendar()
        let today = QuestDay(now, calendar: calendar)
        var parent = Quest()
        parent.title = "Study for 60 minutes"
        parent.period = .monthly
        parent.start = today
        parent.deadline = today
        parent.measure = .duration
        parent.target = 60
        var child = Quest()
        child.title = "Study"
        child.start = today
        child.measure = .duration
        child.target = 30
        child.parentID = parent.id
        child.parentCredit = 30
        var book = QuestBook()
        try book.save(parent, today: today)
        try book.save(child, today: today)
        XCTAssertThrowsError(try book.setStatus(.complete, for: child.id, at: now, calendar: calendar))
        try book.setAmount(30, for: parent.id, at: now, calendar: calendar)
        try book.setAmount(30, for: child.id, at: now, calendar: calendar)
        for _ in 0..<2 { try book.setStatus(.complete, for: child.id, at: now, calendar: calendar) }
        XCTAssertEqual(book.total(for: parent, on: today), 60)
        XCTAssertEqual(book.events.count, 1)
        try book.setStatus(.complete, for: parent.id, at: now, calendar: calendar)
        try book.setStatus(.open, for: child.id, at: now, calendar: calendar)
        XCTAssertEqual(book.total(for: parent, on: today), 30)
        XCTAssertEqual(book.record(for: parent, on: today)?.status, .open)
        XCTAssertEqual(book.events.map(\.status), [.complete, .complete, .open, .open])
    }

    func testSubtaskAndExcusedOccurrence() throws {
        let now = date(2026, 11, 27)
        let calendar = calendar()
        let today = QuestDay(now, calendar: calendar)
        var quest = Quest()
        quest.title = "Pack"
        quest.start = today
        quest.measure = .subtasks
        let task = QuestSubtask(title: "Notebook")
        quest.subtasks = [task]
        var book = QuestBook()
        try book.save(quest, today: today)
        try book.setStatus(.excused, for: quest.id, at: now, calendar: calendar)
        XCTAssertThrowsError(try book.toggle(task.id, for: quest.id, at: now, calendar: calendar))
        try book.setStatus(.open, for: quest.id, at: now, calendar: calendar)
        try book.toggle(task.id, for: quest.id, at: now, calendar: calendar)
        try book.setStatus(.complete, for: quest.id, at: now, calendar: calendar)
        XCTAssertEqual(book.record(for: quest, on: today)?.status, .complete)
    }
}
