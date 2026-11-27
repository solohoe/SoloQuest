import Foundation
import XCTest
@testable import SoloQuest

final class DailyPlanningTests: XCTestCase {
    private var calendar: Calendar { QuestDay.calendar }

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(date(value), calendar: calendar) }

    private func task(_ name: String, profile: UUID? = nil) -> Quest {
        var quest = Quest()
        quest.title = name
        quest.start = day(2)
        quest.lifeProfileID = profile
        return quest
    }

    func testThreePrioritiesAndReflectionAreScopedAndPersisted() throws {
        var profile = Profile()
        let personal = LifeProfile(name: "Personal")
        try profile.questBook.saveLifeProfile(personal)
        profile.questBook.selectLifeProfile(personal.id)
        let tasks = (1...4).map { task("Task " + String($0), profile: personal.id) }
        for quest in tasks { try profile.questBook.save(quest, today: day(2)) }
        for quest in tasks.prefix(3) { try profile.questBook.togglePriority(quest.id, on: day(2)) }
        XCTAssertThrowsError(try profile.questBook.togglePriority(tasks[3].id, on: day(2)))
        try profile.questBook.togglePriority(tasks[1].id, on: day(2))
        profile.questBook.saveReflection("A good day", on: day(2))
        XCTAssertEqual(profile.questBook.plan(for: day(2)).priorities, [tasks[0].id, tasks[2].id])
        profile.questBook.selectLifeProfile(nil)
        XCTAssertTrue(profile.questBook.plan(for: day(2)).reflection.isEmpty)
        profile.questBook.selectLifeProfile(personal.id)
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile)).profile
        XCTAssertEqual(restored.questBook.plan(for: day(2)).reflection, "A good day")
    }

    func testBulkMoveIsAtomicWhenOneDestinationHasProgress() throws {
        var book = QuestBook()
        let first = task("Read")
        var second = task("Practice")
        second.measure = .number
        second.target = 3
        try book.save(first, today: day(2))
        try book.save(second, today: day(2))
        try book.setAmount(1, for: second.id, at: date(3), calendar: calendar)

        let initial = book
        XCTAssertThrowsError(try book.applyReview(.tomorrow, to: [first.id, second.id], on: day(2),
                                                   now: date(2), calendar: calendar))
        XCTAssertEqual(book, initial)
        try book.applyReview(.reschedule(day(4)), to: [first.id, second.id], on: day(2),
                             now: date(2), calendar: calendar)
        XCTAssertTrue(book.visible(.daily, today: day(2)).isEmpty)
        XCTAssertEqual(book.reviewTasks(on: day(2)).count, 2)
        XCTAssertEqual(book.visible(.daily, today: day(4)).count, 2)
        XCTAssertTrue(book.records.allSatisfy { $0.status == .open })
    }

    func testReviewTotalsReflectReversedGrantsAndStudyTime() throws {
        var profile = Profile()
        let quest = task("Read")
        try profile.questBook.save(quest, today: day(2))
        try profile.questBook.setStatus(.complete, for: quest.id, at: date(2), calendar: calendar)
        try profile.study.log(plan: StudyPlan(), minutes: 30, ended: date(2), now: date(2), calendar: calendar)
        profile.reconcileGame(now: date(2))
        let first = profile.reviewTotals(on: day(2))
        XCTAssertGreaterThan(first.xp, 60)
        XCTAssertEqual(first.studySeconds, 1_800)
        try profile.questBook.setStatus(.open, for: quest.id, at: date(2), calendar: calendar)
        profile.reconcileGame(now: date(2))
        let reversed = profile.reviewTotals(on: day(2))
        XCTAssertLessThan(reversed.xp, first.xp)
        XCTAssertEqual(reversed.studySeconds, first.studySeconds)
    }
}
