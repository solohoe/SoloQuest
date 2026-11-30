import Foundation
import XCTest
@testable import SoloQuest

final class TimeGoalAndScheduleTests: XCTestCase {
    /// Saturday, 16 January 2027 at 08:00 UTC.
    private let saturday = Date(timeIntervalSince1970: 1_800_000_000 + 86_400)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
    private func day(_ offset: Int) -> QuestDay { QuestDay(saturday.addingTimeInterval(Double(offset) * 86_400), calendar: calendar) }

    func testWeekdayTasksWaitInLaterOnWeekendsWithTheirNextDay() throws {
        var book = QuestBook()
        let today = day(0)
        var weekdays = Quest(title: "Standup", start: today)
        weekdays.recurrence = .workdays
        var future = Quest(title: "Dentist", start: day(4))
        future.recurrence = .once
        var daily = Quest(title: "Stretch", start: today)
        daily.recurrence = .everyDay
        for task in [weekdays, future, daily] { try book.save(task, today: today) }

        XCTAssertEqual(weekdays.nextScheduledDay(from: today, draft: true, calendar: calendar), day(2), "Saturday to Monday")
        let saved = try XCTUnwrap(book.quests.first { $0.id == weekdays.id })
        XCTAssertFalse(saved.isScheduled(on: today, calendar: calendar))
        XCTAssertEqual(saved.nextScheduledDay(from: today, calendar: calendar), day(2))

        let later = book.laterTasks(today: today, calendar: calendar)
        XCTAssertEqual(later.map(\.task.title), ["Standup", "Dentist"])
        XCTAssertEqual(later.map(\.next), [day(2), day(4)])
        XCTAssertFalse(later.contains { $0.task.id == daily.id }, "Tasks due today stay in Today")

        var selected = Quest(title: "Gym", start: today)
        selected.recurrence = .weekdays
        selected.weekdays = []
        XCTAssertNil(selected.nextScheduledDay(from: today, draft: true, calendar: calendar), "No days chosen means no upcoming days")
    }

    func testTimeGoalTasksCompleteFromFocusTime() throws {
        var profile = Profile()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let today = QuestDay(now)
        var study = Quest(title: "Study networking", start: today)
        study.measure = .duration
        study.target = 30
        study.unit = "minutes"
        try profile.questBook.save(study, today: today)
        XCTAssertEqual(study.timeGoalMinutes, 30)
        XCTAssertNil(Quest(title: "Plain").timeGoalMinutes)
        XCTAssertFalse(profile.questBook.ready(study, on: today))

        let plan = try profile.taskFocusPlan(for: study.id, mode: .countdown, minutes: 30, at: now)
        try profile.study.start(plan, at: now)
        profile.study.act(.stop, at: now.addingTimeInterval(20 * 60))
        profile.reconcileGame(now: now.addingTimeInterval(20 * 60))
        XCTAssertEqual(profile.questBook.total(for: study, on: today), 20)
        XCTAssertNotEqual(profile.questBook.record(for: study, on: today)?.status, .complete)

        try profile.study.start(profile.taskFocusPlan(for: study.id, mode: .countdown, minutes: 10, at: now), at: now.addingTimeInterval(1_500))
        profile.study.act(.stop, at: now.addingTimeInterval(1_500 + 10 * 60))
        profile.reconcileGame(now: now.addingTimeInterval(1_500 + 10 * 60))
        XCTAssertEqual(profile.questBook.record(for: study, on: today)?.status, .complete)
    }
}
