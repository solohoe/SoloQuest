import Foundation
import XCTest
@testable import SoloQuest

final class TaskOrderAndKeepUntilDoneTests: XCTestCase {
    private var calendar: Calendar { QuestDay.calendar }

    private func time(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(time(value), calendar: calendar) }

    private func task(_ title: String, start: Int = 1, once: Bool = false) -> Quest {
        var quest = Quest()
        quest.title = title
        quest.start = day(start)
        if once { quest.recurrence = .once }
        return quest
    }

    // MARK: Keep until done

    func testKeepUntilDoneCarriesEveryDayUntilCheckedOffAndPaysOnce() throws {
        var profile = Profile()
        var item = task("Renew passport", once: true)
        profile.questBook.setKeepsUntilDone(true, for: &item)
        XCTAssertEqual(item.unfinishedPolicy, .nextDay)
        try profile.questBook.save(item, today: day(1))
        profile.reconcileGame(now: time(1))

        for next in 2...4 {
            profile.reconcileGame(now: time(next))
            let stored = try XCTUnwrap(profile.questBook.quests.first)
            XCTAssertTrue(stored.isScheduled(on: day(next)), "Carried onto day \(next)")
            XCTAssertFalse(stored.isScheduled(on: day(next - 1)))
            XCTAssertEqual(profile.questBook.carriedFrom(stored, on: day(next)), day(1))
            XCTAssertEqual(profile.questBook.visible(.daily, today: day(next)).map(\.id), [item.id])
        }
        XCTAssertEqual(profile.questBook.records.count, 1)
        let record = try XCTUnwrap(profile.questBook.records.first)
        let rewardID = "quest-" + record.id.uuidString
        XCTAssertTrue(profile.progression.ledger.filter { $0.id == rewardID }.isEmpty)

        try profile.questBook.setStatus(.complete, for: item.id, at: time(4))
        profile.reconcileGame(now: time(4))
        profile.reconcileGame(now: time(6))
        let done = try XCTUnwrap(profile.questBook.quests.first)
        XCTAssertEqual(profile.questBook.record(for: done, on: day(4))?.status, .complete)
        XCTAssertFalse(done.isScheduled(on: day(6)))
        XCTAssertEqual(profile.progression.ledger.filter { $0.id == rewardID && $0.active }.count, 1)

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile))
        XCTAssertEqual(restored.profile.questBook, profile.questBook)
    }

    func testKeepUntilDoneKeepsProgressAcrossDays() throws {
        var book = QuestBook()
        var item = task("Write report", once: true)
        item.measure = .number
        item.target = 10
        book.setKeepsUntilDone(true, for: &item)
        try book.save(item, today: day(1))
        try book.setAmount(3, for: item.id, at: time(1))
        book.handleUnfinished(at: time(1))
        book.handleUnfinished(at: time(2))
        book.handleUnfinished(at: time(3))
        let stored = try XCTUnwrap(book.quests.first)
        XCTAssertEqual(book.record(for: stored, on: day(3))?.amount, 3)
        XCTAssertEqual(stored.occurrenceMoves?.count, 2)
    }

    func testKeepUntilDoneToggleRespectsInheritedPolicy() throws {
        var book = QuestBook()
        var item = task("Stretch")
        XCTAssertFalse(book.keepsUntilDone(item))
        book.setKeepsUntilDone(false, for: &item)
        XCTAssertNil(item.unfinishedPolicy)

        book.defaultUnfinishedPolicy = .nextDay
        XCTAssertTrue(book.keepsUntilDone(item))
        book.setKeepsUntilDone(false, for: &item)
        XCTAssertEqual(item.unfinishedPolicy, .fresh)
        XCTAssertFalse(book.keepsUntilDone(item))
        book.setKeepsUntilDone(true, for: &item)
        XCTAssertNil(item.unfinishedPolicy)
        XCTAssertTrue(book.keepsUntilDone(item))

        try book.save(item, today: day(1))
        try book.setKeepsUntilDone(false, forTask: item.id)
        XCTAssertEqual(book.quests.first?.unfinishedPolicy, .fresh)
        XCTAssertThrowsError(try book.setKeepsUntilDone(true, forTask: UUID()))
    }

    func testTaskWithoutKeepUntilDoneStaysOnItsDay() throws {
        var book = QuestBook()
        let item = task("Call the bank", once: true)
        try book.save(item, today: day(1))
        book.handleUnfinished(at: time(1))
        book.handleUnfinished(at: time(2))
        let stored = try XCTUnwrap(book.quests.first)
        XCTAssertTrue(stored.isScheduled(on: day(1)))
        XCTAssertFalse(stored.isScheduled(on: day(2)))
        XCTAssertNil(book.carriedFrom(stored, on: day(1)))
    }

    // MARK: Task order

    func testAutomaticOrderPutsTimedThenFlaggedTasksFirst() throws {
        var book = QuestBook()
        let plain = task("Plain")
        var flagged = task("Flagged")
        flagged.priorityLevel = .high
        var late = task("Late")
        late.time = 18 * 60
        var early = task("Early")
        early.time = 7 * 60
        for item in [plain, flagged, late, early] { try book.save(item, today: day(1)) }
        XCTAssertEqual(book.ordered(book.quests).map(\.title), ["Early", "Late", "Flagged", "Plain"])
    }

    func testManualOrderComesFirstAndUnrankedTasksFollow() throws {
        var book = QuestBook()
        let tasks = ["A", "B", "C", "D"].map { task($0) }
        for item in tasks { try book.save(item, today: day(1)) }
        let ids = tasks.map(\.id)

        book.moveTasks(in: ids, fromOffsets: IndexSet(integer: 3), toOffset: 0)
        XCTAssertEqual(book.ordered(book.quests).map(\.title), ["D", "A", "B", "C"])

        XCTAssertTrue(book.shiftTask(tasks[2].id, in: book.ordered(book.quests).map(\.id), to: .top))
        XCTAssertEqual(book.ordered(book.quests).map(\.title), ["C", "D", "A", "B"])
        XCTAssertTrue(book.shiftTask(tasks[2].id, in: book.ordered(book.quests).map(\.id), to: .down))
        XCTAssertEqual(book.ordered(book.quests).map(\.title), ["D", "C", "A", "B"])
        XCTAssertFalse(book.shiftTask(tasks[3].id, in: book.ordered(book.quests).map(\.id), to: .up))

        var timed = task("New timed task")
        timed.time = 6 * 60
        try book.save(timed, today: day(1))
        XCTAssertEqual(book.ordered(book.quests).last?.id, timed.id, "Ranked tasks stay ahead of new ones")

        book.resetTaskOrder()
        XCTAssertNil(book.taskOrder)
        XCTAssertEqual(book.ordered(book.quests).first?.id, timed.id)
    }

    func testReorderingTodayKeepsOtherRankedTasksBelow() throws {
        var book = QuestBook()
        let tasks = ["A", "B", "C"].map { task($0) }
        for item in tasks { try book.save(item, today: day(1)) }
        book.setTaskOrder([tasks[2].id, tasks[1].id, tasks[0].id, UUID(), tasks[2].id])
        XCTAssertEqual(book.taskOrder, [tasks[2].id, tasks[1].id, tasks[0].id])

        // Only A and B are visible: moving A up leaves C, which is hidden today, ranked after them.
        book.moveTasks(in: [tasks[1].id, tasks[0].id], fromOffsets: IndexSet(integer: 1), toOffset: 0)
        XCTAssertEqual(book.taskOrder, [tasks[0].id, tasks[1].id, tasks[2].id])
    }

    func testWidgetListsTasksInYourOrder() throws {
        var profile = Profile()
        let tasks = ["First", "Second", "Third", "Fourth"].map { task($0) }
        for item in tasks { try profile.questBook.save(item, today: day(1)) }
        profile.questBook.setTaskOrder(tasks.reversed().map(\.id))
        let data = WidgetQuestData(profile: profile, at: time(1), calendar: calendar)
        XCTAssertEqual(data.open.prefix(3).map(\.title), ["Fourth", "Third", "Second"])
        XCTAssertEqual(data.next?.title, "Fourth")
    }

    func testOrderSurvivesBackupAndDuplicatesAreRejected() throws {
        var profile = Profile()
        let tasks = ["A", "B"].map { task($0) }
        for item in tasks { try profile.questBook.save(item, today: day(1)) }
        profile.questBook.setTaskOrder([tasks[1].id, tasks[0].id])
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile))
        XCTAssertEqual(restored.profile.questBook.taskOrder, [tasks[1].id, tasks[0].id])

        profile.questBook.taskOrder = [tasks[0].id, tasks[0].id]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile)))
        profile.questBook.taskOrder = [UUID()]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile)))
    }
}
