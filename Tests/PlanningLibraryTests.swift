import Foundation
import XCTest
@testable import SoloQuest

final class PlanningLibraryTests: XCTestCase {
    private func date(_ day: Int) -> Date {
        QuestDay.calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!
    }

    private func day(_ day: Int) -> QuestDay { QuestDay(date(day)) }

    private func task(_ name: String, then start: Int, recurrence: Recurrence = .once) -> Quest {
        var quest = Quest()
        quest.title = name
        quest.start = day(start)
        quest.recurrence = recurrence
        return quest
    }

    func testTemplateAndRoutineApplyWithoutCopiesOfProgress() throws {
        var book = QuestBook()
        let quest = task("Plan the week", then: 1)
        try book.save(quest, today: day(1))
        try book.setStatus(.complete, for: quest.id, at: date(1))
        let template = try book.saveTemplate(for: quest.id)
        XCTAssertEqual(try book.saveTemplate(for: quest.id), template)
        let routine = TaskRoutine(title: "Planning", entries: [RoutineEntry(templateID: template, offset: 1)])
        try book.saveRoutine(routine)
        try book.applyRoutine(routine.id, on: day(2), today: day(2))
        try book.applyRoutine(routine.id, on: day(2), today: day(2))
        let copy = try XCTUnwrap(book.visible(.daily, today: day(3)).first)
        XCTAssertNotEqual(copy.id, quest.id)
        XCTAssertEqual(book.visible(.daily, today: day(3)).count, 1)
        XCTAssertNil(book.record(for: copy, on: day(3)))
        XCTAssertEqual(book.records.count, 1)
    }

    func testCopyPreviewKeepsWeekOffsetsAndReusesExistingSeries() throws {
        var book = QuestBook()
        let reading = task("Read", then: 1, recurrence: .weekly)
        let call = task("Library", then: 3)
        try book.save(reading, today: day(1))
        try book.save(call, today: day(1))
        let rows = book.previewCopy(from: day(1), to: day(8), days: 7)
        XCTAssertEqual(rows.map(\.to), [day(8), day(10)])
        XCTAssertEqual(rows.map(\.duplicate), [true, false])
        XCTAssertEqual(try book.copySchedule(rows, today: day(8)), 1)
        XCTAssertEqual(try book.copySchedule(rows, today: day(8)), 0)
        XCTAssertEqual(book.records.count, 0)
        try book.saveSchedule(rows, start: day(1), name: "Last week")
        let routine = try XCTUnwrap(book.planningLibrary.routines.first)
        XCTAssertEqual(routine.entries.map(\.offset), [0, 2])
    }

    func testRoutineScheduleIsIdempotentAndCanPause() throws {
        var book = QuestBook()
        let quest = task("Stretch", then: 1)
        try book.save(quest, today: day(1))
        let template = try book.saveTemplate(for: quest.id)
        let routine = TaskRoutine(title: "Reset", entries: [RoutineEntry(templateID: template)])
        try book.saveRoutine(routine)
        try book.scheduleRoutine(routine.id, on: day(2), recurrence: .weekly, today: day(2))
        try book.scheduleRoutine(routine.id, on: day(2), recurrence: .weekly, today: day(2))
        XCTAssertEqual(book.quests.filter { $0.routineID == routine.id }.count, 1)
        XCTAssertEqual(book.visible(.daily, today: day(9)).count, 1)
        try book.pauseRoutineTasks(routine.id, today: day(10))
        XCTAssertEqual(book.visible(.daily, today: day(9)).count, 1)
        XCTAssertTrue(book.visible(.daily, today: day(16)).isEmpty)
        var profile = Profile()
        profile.questBook = book
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.questBook, book)
    }
}
