import Foundation
import XCTest
@testable import SoloQuest

final class QuestRecurrenceTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        result.firstWeekday = 2
        return result
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> QuestDay {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day))!
        return QuestDay(date, calendar: calendar)
    }

    private func quest(_ recurrence: Recurrence, from start: QuestDay,
                       change: (inout Quest) -> Void = { _ in }) -> Quest {
        var quest = Quest()
        quest.recurrence = recurrence
        quest.title = "Practice"
        quest.start = start
        change(&quest)
        quest.scheduleHistory = [quest.revision(effective: start)]
        return quest
    }

    func testMonthlyAndYearlyAnchorsClampWithoutDrift() {
        let month = quest(.monthly, from: day(2028, 1, 31))
        XCTAssertTrue(month.isScheduled(on: day(2028, 2, 29), calendar: calendar))
        XCTAssertFalse(month.isScheduled(on: day(2028, 3, 29), calendar: calendar))
        XCTAssertTrue(month.isScheduled(on: day(2028, 3, 31), calendar: calendar))
        let year = quest(.yearly, from: day(2028, 2, 29))
        XCTAssertTrue(year.isScheduled(on: day(2029, 2, 28), calendar: calendar))
        XCTAssertTrue(year.isScheduled(on: day(2032, 2, 29), calendar: calendar))
        let quarter = quest(.quarterly, from: day(2028, 1, 31))
        XCTAssertFalse(quarter.isScheduled(on: day(2028, 3, 31), calendar: calendar))
        XCTAssertTrue(quarter.isScheduled(on: day(2028, 4, 30), calendar: calendar))
    }

    func testWeekPatternsAndIntervalCrossDaylightSaving() {
        let monday = day(2026, 3, 2)
        let alternating = quest(.alternating, from: monday) {
            $0.weekdays = [2]
            $0.recurrenceOptions = RecurrenceOptions(alternateWeekdays: [4])
        }
        XCTAssertTrue(alternating.isScheduled(on: monday, calendar: calendar))
        XCTAssertFalse(alternating.isScheduled(on: day(2026, 3, 9), calendar: calendar))
        XCTAssertTrue(alternating.isScheduled(on: day(2026, 3, 11), calendar: calendar))
        XCTAssertTrue(alternating.isScheduled(on: day(2026, 3, 16), calendar: calendar))
        let biweekly = quest(.biweekly, from: monday)
        XCTAssertTrue(biweekly.isScheduled(on: day(2026, 3, 16), calendar: calendar))
    }

    func testWeekdayRulesAndExceptions() {
        let start = day(2026, 3, 1)
        let first = quest(.firstWeekday, from: start)
        let last = quest(.lastWeekday, from: start)
        XCTAssertTrue(first.isScheduled(on: day(2026, 3, 2), calendar: calendar))
        XCTAssertTrue(last.isScheduled(on: day(2026, 3, 30), calendar: calendar))
        let excluded = day(2026, 3, 30)
        let series = quest(.workdays, from: start) {
            $0.recurrenceOptions = RecurrenceOptions(end: day(2026, 3, 31), excluded: [excluded])
        }
        XCTAssertFalse(series.isScheduled(on: day(2026, 3, 29), calendar: calendar))
        XCTAssertFalse(series.isScheduled(on: excluded, calendar: calendar))
        XCTAssertTrue(series.isScheduled(on: day(2026, 3, 31), calendar: calendar))
        XCTAssertFalse(series.isScheduled(on: day(2026, 4, 1), calendar: calendar))
    }

    func testRepeatKeepsConfigurationButDoesNotCopyProgressOrDuplicate() throws {
        let today = day(2026, 3, 2)
        let tomorrow = day(2026, 3, 3)
        let nextWeek = day(2026, 3, 9)
        var original = quest(.weekly, from: today) {
            $0.measure = .number
            $0.target = 10
            $0.customXP = 50
        }
        original.notes = "Used every time"
        var book = QuestBook()
        try book.save(original, today: today)
        let date = try XCTUnwrap(today.date(in: calendar))
        try book.setAmount(5, for: original.id, at: date, calendar: calendar)
        let repeatID = try book.repeatTask(original.id, on: tomorrow, today: today)
        XCTAssertEqual(try book.repeatTask(original.id, on: tomorrow, today: today), repeatID)
        XCTAssertEqual(try book.repeatTask(original.id, on: nextWeek, today: today), original.id)
        XCTAssertEqual(book.quests.count, 2)
        let copy = try XCTUnwrap(book.quests.first { $0.id == repeatID })
        XCTAssertEqual(copy.notes, original.notes)
        XCTAssertEqual(copy.customXP, original.customXP)
        XCTAssertEqual(book.total(for: copy, on: tomorrow), 0)
        XCTAssertEqual(book.total(for: original, on: today), 5)
        XCTAssertEqual(book.events.count, 0)
    }

    func testLegacyRevisionDecodesWithoutOptions() throws {
        let old = Data(#"{"effective":{"year":2026,"month":3,"day":2},"start":{"year":2026,"month":3,"day":2},"recurrence":"weekdays","weekdays":[2],"interval":2,"paused":false}"#.utf8)
        let revision = try JSONDecoder().decode(ScheduleRevision.self, from: old)
        XCTAssertNil(revision.options)
        XCTAssertTrue(revision.includes(day(2026, 3, 9), calendar: calendar))
        XCTAssertFalse(revision.includes(day(2026, 3, 10), calendar: calendar))
    }
}
