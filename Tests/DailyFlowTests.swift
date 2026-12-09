import Foundation
import XCTest
@testable import SoloQuest

final class DailyFlowTests: XCTestCase {
    private var calendar: Calendar { QuestDay.calendar }

    private func time(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func day(_ value: Int) -> QuestDay { QuestDay(time(value), calendar: calendar) }

    private func task(_ title: String, start: Int = 1, once: Bool = true) -> Quest {
        var quest = Quest()
        quest.title = title
        quest.start = day(start)
        if once { quest.recurrence = .once }
        return quest
    }

    // MARK: Continue tomorrow keeps the task on today

    func testContinueTomorrowStaysTodayThenCarriesWithProgress() throws {
        var book = QuestBook()
        var item = task("Write report")
        item.measure = .number
        item.target = 10
        try book.save(item, today: day(1))
        book.handleUnfinished(at: time(1))
        try book.setAmount(4, for: item.id, at: time(1))
        try book.setContinuesTomorrow(true, taskID: item.id, on: day(1))

        let today = try XCTUnwrap(book.quests.first)
        XCTAssertTrue(today.isScheduled(on: day(1)), "It stays on today")
        XCTAssertEqual(book.visible(.daily, today: day(1)).map(\.id), [item.id])
        XCTAssertTrue(book.continuesTomorrow(today, on: day(1)))
        try book.setAmount(6, for: item.id, at: time(1))

        book.handleUnfinished(at: time(2))
        let moved = try XCTUnwrap(book.quests.first)
        XCTAssertFalse(moved.isScheduled(on: day(1)))
        XCTAssertTrue(moved.isScheduled(on: day(2)))
        XCTAssertEqual(book.record(for: moved, on: day(2))?.amount, 6)
        XCTAssertNil(book.carryRequests, "Used requests are cleared")

        book.handleUnfinished(at: time(3))
        XCTAssertTrue(try XCTUnwrap(book.quests.first).isScheduled(on: day(2)), "A one-off request carries once")
    }

    func testFinishedOrCancelledRequestsDoNotMove() throws {
        var book = QuestBook()
        let finished = task("Finish today")
        let cancelled = task("Changed my mind")
        try book.save(finished, today: day(1))
        try book.save(cancelled, today: day(1))
        book.handleUnfinished(at: time(1))
        try book.setContinuesTomorrow(true, taskID: finished.id, on: day(1))
        try book.setContinuesTomorrow(true, taskID: cancelled.id, on: day(1))
        try book.setContinuesTomorrow(false, taskID: cancelled.id, on: day(1))
        XCTAssertEqual(book.carryRequests?.count, 1)
        try book.setStatus(.complete, for: finished.id, at: time(1))

        book.handleUnfinished(at: time(2))
        XCTAssertTrue(book.quests.allSatisfy { $0.isScheduled(on: day(1)) && !$0.isScheduled(on: day(2)) })
        XCTAssertNil(book.carryRequests)
        XCTAssertThrowsError(try book.setContinuesTomorrow(true, taskID: finished.id, on: day(5)))
        XCTAssertThrowsError(try book.setContinuesTomorrow(true, taskID: UUID(), on: day(1)))
    }

    func testRequestOverridesSkipPolicy() throws {
        var book = QuestBook()
        book.defaultUnfinishedPolicy = .skip
        let item = task("Call the dentist")
        try book.save(item, today: day(1))
        book.handleUnfinished(at: time(1))
        try book.setContinuesTomorrow(true, taskID: item.id, on: day(1))
        book.handleUnfinished(at: time(2))
        let stored = try XCTUnwrap(book.quests.first)
        XCTAssertTrue(stored.isScheduled(on: day(2)))
        XCTAssertNil(book.records.first { $0.status == .skipped })
    }

    // MARK: Everyday tasks and widget choices

    func testEverydayTasksAreRepeatingDailyTasks() {
        XCTAssertTrue(task("Read", once: false).isEveryday)
        XCTAssertFalse(task("Buy filament").isEveryday)
        var weekly = task("Review", once: false)
        weekly.period = .weekly
        XCTAssertFalse(weekly.isEveryday)
    }

    func testWidgetsShowChosenTasksOnlyWhenAnyAreChosen() throws {
        var profile = Profile()
        let tasks = ["Stretch", "Read", "Print bracket", "Email"].map { task($0) }
        for item in tasks { try profile.questBook.save(item, today: day(1)) }
        profile.questBook.setTaskOrder(tasks.map(\.id))
        XCTAssertEqual(WidgetQuestData(profile: profile, at: time(1), calendar: calendar).open.count, 4)

        try profile.questBook.setShowOnWidgets(true, taskID: tasks[3].id)
        try profile.questBook.setShowOnWidgets(true, taskID: tasks[1].id)
        let data = WidgetQuestData(profile: profile, at: time(1), calendar: calendar)
        XCTAssertEqual(data.open.map(\.title), ["Read", "Email"])
        XCTAssertEqual(data.next?.title, "Read")

        try profile.questBook.setShowOnWidgets(false, taskID: tasks[3].id)
        try profile.questBook.setShowOnWidgets(false, taskID: tasks[1].id)
        XCTAssertTrue(profile.questBook.quests.allSatisfy { $0.showOnWidgets == nil })
        XCTAssertEqual(WidgetQuestData(profile: profile, at: time(1), calendar: calendar).open.count, 4)
    }

    // MARK: Wins

    func testWinsAreLoggedPerDayAndSurviveBackup() throws {
        var profile = Profile()
        XCTAssertNil(profile.questBook.logWin("   ", on: day(1), at: time(1)))
        let first = try XCTUnwrap(profile.questBook.logWin("  Fixed the printer  ", on: day(1), at: time(1, hour: 9)))
        profile.questBook.logWin("Walked after lunch", on: day(1), at: time(1, hour: 13))
        profile.questBook.logWin("Tomorrow's win", on: day(2), at: time(2))
        XCTAssertEqual(profile.questBook.plan(for: day(1)).wins?.map(\.text), ["Fixed the printer", "Walked after lunch"])
        XCTAssertEqual(profile.questBook.plan(for: day(2)).wins?.count, 1)

        profile.questBook.removeWin(first.id, on: day(1))
        XCTAssertEqual(profile.questBook.plan(for: day(1)).wins?.map(\.text), ["Walked after lunch"])

        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile))
        XCTAssertEqual(restored.profile.questBook.plan(for: day(1)).wins, profile.questBook.plan(for: day(1)).wins)
    }

    // MARK: Project lists

    func testProjectListAddCheckReorderAndSchedule() throws {
        var profile = Profile()
        var project = TaskProject()
        project.name = "3D printing"
        profile.questBook.projects = [project]
        let id = project.id
        var book = profile.questBook
        XCTAssertNil(try book.addListItem("  ", to: id))
        let stand = try XCTUnwrap(try book.addListItem("Phone stand", to: id, at: time(1)))
        let hook = try XCTUnwrap(try book.addListItem("Cable hook", to: id, at: time(1)))
        let box = try XCTUnwrap(try book.addListItem("Filament box", to: id, at: time(1)))
        XCTAssertThrowsError(try book.addListItem("Nowhere", to: UUID()))
        XCTAssertTrue(book.quests.isEmpty, "List items aren't scheduled tasks")

        try book.moveListItems(in: id, fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(book.allProjects[0].listItems?.map(\.title), ["Filament box", "Phone stand", "Cable hook"])

        try book.setListItem(stand.id, done: true, in: id, at: time(2))
        var items = try XCTUnwrap(book.allProjects[0].listItems)
        XCTAssertEqual(items.first { $0.id == stand.id }?.completed, time(2))
        try book.moveListItems(in: id, fromOffsets: IndexSet(integer: 1), toOffset: 0)
        items = try XCTUnwrap(book.allProjects[0].listItems)
        XCTAssertEqual(items.map(\.title), ["Cable hook", "Filament box", "Phone stand"], "Done items stay last")

        try book.renameListItem(hook.id, title: "Cable hook v2", notes: "PETG, 20% infill", in: id)
        XCTAssertThrowsError(try book.renameListItem(hook.id, title: " ", notes: "", in: id))

        let scheduled = try book.scheduleListItem(box.id, in: id, on: day(3), today: day(1), at: time(1))
        XCTAssertEqual(scheduled.projectID, id)
        XCTAssertEqual(scheduled.recurrence, .once)
        XCTAssertTrue(try XCTUnwrap(book.quests.first).isScheduled(on: day(3)))
        XCTAssertTrue(try XCTUnwrap(book.allProjects[0].listItems?.first { $0.id == box.id }).done)
        XCTAssertThrowsError(try book.scheduleListItem(box.id, in: id, on: day(3), today: day(1)), "Only once")

        profile.questBook = book
        let restored = try ProfileBackup.decode(ProfileBackup.encode(profile))
        XCTAssertEqual(restored.profile.questBook.allProjects[0].listItems, book.allProjects[0].listItems)

        try book.removeListItems([stand.id, hook.id, box.id], from: id)
        XCTAssertNil(book.allProjects[0].listItems)
    }

    func testBackupsRejectBrokenListsWinsAndRequests() throws {
        var profile = Profile()
        var project = TaskProject()
        project.name = "Prints"
        project.listItems = [ProjectListItem(title: "Bracket", done: true, created: time(1))]
        profile.questBook.projects = [project]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile)), "Done items need a completion date")

        profile.questBook.projects = []
        profile.questBook.carryRequests = [QuestCarry(questID: UUID(), day: day(1))]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile)))

        profile.questBook.carryRequests = nil
        profile.questBook.dailyPlans = [DailyPlan(day: day(1), wins: [DailyWin(text: "", created: time(1))])]
        XCTAssertThrowsError(try ProfileBackup.decode(ProfileBackup.encode(profile)))
    }
}
