import Foundation
import XCTest
@testable import SoloQuest

final class TimeBlockingTests: XCTestCase {
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return result
    }

    private func day(_ month: Int, _ day: Int) -> QuestDay {
        let date = calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
        return QuestDay(date, calendar: calendar)
    }

    func testWeeklyBlockRetainsItsLocalTimeAcrossDST() throws {
        let before = day(3, 1)
        let after = day(3, 8)
        let block = TimeBlock(title: "Plan the week", day: before, startMinute: 9 * 60, minutes: 30,
                              recurrence: .weekly, ends: after)
        XCTAssertTrue(block.occurs(on: before, calendar: calendar))
        XCTAssertTrue(block.occurs(on: after, calendar: calendar))
        XCTAssertFalse(block.occurs(on: day(3, 15), calendar: calendar))
        let a = try XCTUnwrap(TimeBlock.clock(block.startMinute, on: before, calendar: calendar))
        let b = try XCTUnwrap(TimeBlock.clock(block.startMinute, on: after, calendar: calendar))
        XCTAssertEqual(calendar.component(.hour, from: b), 9)
        XCTAssertEqual(b.timeIntervalSince(a), 7 * 86_400 - 3_600)
    }

    func testProjectCalendarGroupsLinkedBlocksAndDeadlines() throws {
        var profile = Profile()
        let today = day(11, 3)
        let personal = LifeProfile(name: "Personal")
        try profile.questBook.saveLifeProfile(personal)
        let project = TaskProject(name: "Home", lifeProfileID: personal.id, start: today, deadline: today)
        try profile.questBook.saveProject(project)
        let task = Quest(title: "Measure", start: today, lifeProfileID: personal.id, projectID: project.id)
        try profile.questBook.save(task, today: today)
        let unassigned = TimeBlock(title: "Other", day: today)
        try profile.questBook.saveBlock(unassigned)
        let linked = TimeBlock(day: today, startMinute: 11 * 60, taskID: task.id)
        try profile.questBook.saveBlock(linked)
        let plan = profile.questBook.calendarPlan(on: today, projectID: project.id, calendar: calendar)
        XCTAssertEqual(plan.blocks.map(\.title), ["Measure"])
        XCTAssertTrue(plan.unscheduled.isEmpty)
        XCTAssertEqual(plan.deadlines.map(\.title), ["Home"])
        XCTAssertEqual(try ProfileBackup.decode(ProfileBackup.encode(profile)).profile.questBook, profile.questBook)
    }

    func testWorkCapacityMergesOverlappingBlocks() throws {
        var book = QuestBook()
        let work = LifeProfile(name: "Work")
        try book.saveLifeProfile(work)
        book.selectLifeProfile(work.id)
        let date = day(11, 3)
        try book.saveBlock(TimeBlock(title: "One", day: date, startMinute: 9 * 60, minutes: 120,
                                     lifeProfileID: work.id))
        try book.saveBlock(TimeBlock(title: "Two", day: date, startMinute: 10 * 60, minutes: 120,
                                     lifeProfileID: work.id))
        XCTAssertEqual(book.freeWorkMinutes(on: date, profile: work, after: 9 * 60), 5 * 60)
        XCTAssertThrowsError(try book.saveBlock(TimeBlock(title: "Invalid", day: date, startMinute: 1430, minutes: 20)))
    }
}
