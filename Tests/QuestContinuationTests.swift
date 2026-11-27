import Foundation
import XCTest
@testable import SoloQuest

final class QuestContinuationTests: XCTestCase {
    private var calendar: Calendar { QuestDay.calendar }

    private func time(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(time(value), calendar: calendar) }

    func testContinueKeepsSubtasksIdentityAndOneReward() throws {
        var profile = Profile()
        var task = Quest()
        task.title = "Pack for the trip"
        task.start = day(1)
        task.measure = .subtasks
        task.subtasks = [QuestSubtask(title: "Pack clothes"), QuestSubtask(title: "Pack charger")]
        try profile.questBook.save(task, today: day(1))
        try profile.questBook.toggle(task.subtasks[0].id, for: task.id, at: time(1))
        let original = try XCTUnwrap(profile.questBook.record(for: task, on: day(1)))

        for _ in 0..<2 {
            try profile.questBook.moveTask(task.id, from: day(1), to: day(2), reason: .continueWork, at: time(1))
        }
        let moved = try XCTUnwrap(profile.questBook.quests.first)
        XCTAssertEqual(profile.questBook.record(for: moved, on: day(2))?.id, original.id)
        XCTAssertEqual(profile.questBook.record(for: moved, on: day(2))?.checked, [task.subtasks[0].id])
        XCTAssertFalse(moved.isScheduled(on: day(1)))
        XCTAssertTrue(moved.wasPlanned(on: day(1), calendar: calendar))
        XCTAssertEqual(profile.questBook.visible(.daily, today: day(2)).count, 1)
        profile.reconcileGame(now: time(2))
        XCTAssertTrue(profile.progression.ledger.isEmpty)

        try profile.questBook.toggle(task.subtasks[1].id, for: task.id, at: time(2))
        try profile.questBook.setStatus(.complete, for: task.id, at: time(2))
        profile.reconcileGame(now: time(2))
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == "quest-" + original.id.uuidString }.count, 1)
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile))
        XCTAssertEqual(restored.profile.questBook, profile.questBook)
    }

    func testContinueTransfersRecordedStudyTimeAndBlocksConflicts() throws {
        var profile = Profile()
        var task = Quest()
        task.title = "Read for one hour"
        task.start = day(1)
        task.measure = .duration
        task.target = 60
        try profile.questBook.save(task, today: day(1))
        var plan = StudyPlan()
        plan.quests = [task.id]
        try profile.study.log(plan: plan, minutes: 25, ended: time(1), now: time(1))
        profile.reconcileGame(now: time(1))
        try profile.questBook.setAmount(10, for: task.id, at: time(2))
        XCTAssertThrowsError(try profile.questBook.moveTask(task.id, from: day(1), to: day(2),
                                                            reason: .continueWork, at: time(1)))
        try profile.questBook.moveTask(task.id, from: day(1), to: day(3), reason: .continueWork, at: time(1))
        profile.reconcileGame(now: time(1))
        XCTAssertEqual(profile.questBook.total(for: task, on: day(3)), 25)
        XCTAssertEqual(profile.questBook.total(for: task, on: day(1)), 0)
        XCTAssertEqual(profile.study.sessions.first?.day, day(1))
        try profile.study.log(plan: plan, minutes: 35, ended: time(3), now: time(3))
        profile.reconcileGame(now: time(3))
        XCTAssertEqual(profile.questBook.record(for: task, on: day(3))?.status, .complete)
    }

    func testAutomaticHandlingCarriesTrackedWorkAfterSeveralMissedDays() throws {
        var book = QuestBook()
        var task = Quest()
        task.title = "Write documentation"
        task.start = day(1)
        task.measure = .number
        task.target = 10
        book.defaultUnfinishedPolicy = .nextDay
        try book.save(task, today: day(1))
        try book.setAmount(4, for: task.id, at: time(1))
        book.handleUnfinished(at: time(1))
        book.handleUnfinished(at: time(5))
        book.handleUnfinished(at: time(5))
        let stored = try XCTUnwrap(book.quests.first)
        XCTAssertEqual(stored.occurrenceMoves?.count, 1)
        XCTAssertEqual(book.record(for: stored, on: day(5))?.amount, 4)
        XCTAssertEqual(book.records.count, 1)
    }

    func testCanRescheduleAFutureOneTimeTaskEarlier() throws {
        var book = QuestBook()
        var task = Quest()
        task.title = "Call the library"
        task.start = day(5)
        task.recurrence = .once
        try book.save(task, today: day(1))
        try book.moveTask(task.id, from: day(5), to: day(2), reason: .reschedule, at: time(1))
        let moved = try XCTUnwrap(book.quests.first)
        XCTAssertTrue(moved.isScheduled(on: day(2)))
        XCTAssertFalse(moved.isScheduled(on: day(5)))
        XCTAssertEqual(book.records.count, 1)
    }
}
